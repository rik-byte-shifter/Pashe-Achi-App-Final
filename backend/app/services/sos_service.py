import asyncio
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Optional

from fastapi import HTTPException, status
from sqlalchemy import or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import generate_opaque_token, hash_token
from app.db.models import (
    AuditLog,
    BlockedUser,
    EmergencyContact,
    NotificationJob,
    SosAcknowledgement,
    SosEvent,
    SosEventLog,
    SosLocation,
    SosRecipient,
    SosShare,
    TrustedCircle,
    TrustedCircleMember,
    User,
    UserPreference,
)
from app.schemas.sos import (
    PublicSosShareResponse,
    SosCreateRequest,
    SosLocationResponse,
    SosLocationUpdateRequest,
    SosResponse,
    SosShareResponse,
)
from app.websocket.manager import ws_manager


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _as_utc(dt: datetime) -> datetime:
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=timezone.utc)


def _to_wkt(lat: float, lng: float) -> str:
    return f"SRID=4326;POINT({lng} {lat})"


def _parse_wkt(val: object) -> tuple[Optional[float], Optional[float]]:
    if val is None:
        return None, None
    raw = getattr(val, "data", val)
    if isinstance(raw, (bytes, bytearray)):
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            # Standard 21-byte WKB Point (1 byte order + 4 type + 8 X(lng) + 8 Y(lat))
            import struct
            if len(raw) >= 21:
                endian = "<" if raw[0] == 1 else ">"
                lng, lat = struct.unpack(f"{endian}dd", raw[5:21])
                return lat, lng
            return None, None
    else:
        text = str(raw)
    if "POINT(" in text:
        inner = text.split("POINT(", 1)[1].split(")", 1)[0].strip()
        parts = inner.split()
        if len(parts) == 2:
            return float(parts[1]), float(parts[0])
    return None, None


class SosService:
    """Transactional SOS lifecycle, outbox dispatch, share links, and authorization."""

    MAX_FUTURE_SKEW = timedelta(minutes=5)
    MAX_LIVE_LOCATION_AGE = timedelta(hours=24)
    _idempotency_locks: dict[uuid.UUID, asyncio.Lock] = {}

    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    def _validate_location_freshness(
        self,
        captured_at: Optional[datetime],
        *,
        allow_stale: bool,
    ) -> datetime:
        now = _utcnow()
        if captured_at is None:
            return now
        ts = _as_utc(captured_at)
        if ts > now + self.MAX_FUTURE_SKEW:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Location timestamp cannot be in the future",
            )
        if not allow_stale and (now - ts) > self.MAX_LIVE_LOCATION_AGE:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Live location update is stale (older than 24h)",
            )
        return ts

    async def can_access_sos(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        roles: list[str],
    ) -> bool:
        if "admin" in roles or "moderator" in roles:
            return True
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            return False
        if sos.user_id == user_id:
            return True
        recipient = await self.db.scalar(
            select(SosRecipient).where(
                SosRecipient.sos_event_id == sos_id,
                SosRecipient.recipient_id == user_id,
            )
        )
        if recipient is not None:
            return True
        circle_member = await self.db.scalar(
            select(TrustedCircleMember)
            .join(TrustedCircle, TrustedCircle.id == TrustedCircleMember.circle_id)
            .where(
                TrustedCircle.owner_id == sos.user_id,
                TrustedCircleMember.user_id == user_id,
                TrustedCircleMember.invitation_status == "accepted",
            )
        )
        return circle_member is not None

    def _to_response(self, sos: SosEvent) -> SosResponse:
        lat, lng = _parse_wkt(sos.location)
        return SosResponse(
            id=sos.id,
            user_id=sos.user_id,
            event_type=sos.event_type,
            status=sos.status,
            latitude=lat,
            longitude=lng,
            is_automatic=sos.is_automatic,
            is_stealth=sos.is_stealth,
            description=sos.description,
            created_at=sos.created_at,
            acknowledged_at=sos.acknowledged_at,
            resolved_at=sos.resolved_at,
        )

    async def create_sos(
        self,
        *,
        user_id: uuid.UUID,
        payload: SosCreateRequest,
    ) -> tuple[SosResponse, bool]:
        """Idempotent transactional SOS + outbox creation. Returns (response, created_new)."""
        lock = self._idempotency_locks.setdefault(payload.id, asyncio.Lock())
        async with lock:
            return await self._create_sos_locked(user_id=user_id, payload=payload)

    async def _create_sos_locked(
        self,
        *,
        user_id: uuid.UUID,
        payload: SosCreateRequest,
    ) -> tuple[SosResponse, bool]:
        existing = await self.db.get(SosEvent, payload.id)
        if existing is not None:
            if existing.user_id != user_id:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="SOS ID belongs to another user",
                )
            return self._to_response(existing), False

        captured_at = self._validate_location_freshness(
            payload.captured_at,
            allow_stale=True,
        )
        loc_wkt = (
            _to_wkt(payload.latitude, payload.longitude)
            if payload.latitude is not None and payload.longitude is not None
            else None
        )

        # Resolve Close Circle members + registered emergency contacts by phone_hash
        circle_member_ids = set(
            (
                await self.db.scalars(
                    select(TrustedCircleMember.user_id)
                    .join(TrustedCircle, TrustedCircle.id == TrustedCircleMember.circle_id)
                    .where(
                        TrustedCircle.owner_id == user_id,
                        TrustedCircleMember.invitation_status == "accepted",
                    )
                )
            ).all()
        )
        contact_hashes = (
            await self.db.scalars(
                select(EmergencyContact.phone_hash).where(EmergencyContact.user_id == user_id)
            )
        ).all()
        contact_user_ids: set[uuid.UUID] = set()
        if contact_hashes:
            contact_user_ids = set(
                (
                    await self.db.scalars(
                        select(User.id).where(
                            User.phone_hash.in_(contact_hashes),
                            User.id != user_id,
                            User.account_status == "active",
                        )
                    )
                ).all()
            )

        candidate_ids = (circle_member_ids | contact_user_ids) - {user_id}
        recipient_users: list[User] = []
        if candidate_ids:
            blocked_rows = (
                await self.db.scalars(
                    select(BlockedUser).where(
                        or_(
                            (BlockedUser.blocker_id == user_id) & (BlockedUser.blocked_id.in_(candidate_ids)),
                            (BlockedUser.blocked_id == user_id) & (BlockedUser.blocker_id.in_(candidate_ids)),
                        )
                    )
                )
            ).all()
            blocked_ids = {
                b.blocked_id if b.blocker_id == user_id else b.blocker_id for b in blocked_rows
            }
            allowed_ids = candidate_ids - blocked_ids
            if allowed_ids:
                recipient_users = list(
                    (
                        await self.db.scalars(
                            select(User).where(
                                User.id.in_(allowed_ids),
                                User.account_status == "active",
                            )
                        )
                    ).all()
                )

        sender = await self.db.get(User, user_id)
        sender_name = sender.display_name if sender else "Close Circle Member"

        initial_status = "notification_pending" if recipient_users else "received_by_server"
        sos = SosEvent(
            id=payload.id,
            user_id=user_id,
            event_type=payload.event_type,
            status=initial_status,
            location=loc_wkt,
            location_accuracy_m=payload.accuracy_meters,
            location_captured_at=captured_at,
            is_automatic=payload.is_automatic,
            is_stealth=payload.is_stealth,
            description=payload.description,
        )

        try:
            self.db.add(sos)
            await self.db.flush()

            if loc_wkt is not None:
                self.db.add(
                    SosLocation(
                        sos_event_id=sos.id,
                        location=loc_wkt,
                        accuracy_meters=payload.accuracy_meters,
                        captured_at=captured_at,
                    )
                )

            sos_notif_data = {
                "type": "sos_alert",
                "sos_event_id": str(sos.id),
                "alertId": str(sos.id),
                "sender_id": str(user_id),
                "sender_name": sender_name,
                "event_type": sos.event_type,
                "is_stealth": sos.is_stealth,
                "latitude": payload.latitude,
                "longitude": payload.longitude,
            }
            sos_notif_title = f"🚨 SOS Alert from {sender_name}"
            sos_notif_body = (
                f"{sender_name} triggered an SOS! Tap to view live location and respond."
            )
            for recipient in recipient_users:
                self.db.add(
                    SosRecipient(
                        sos_event_id=sos.id,
                        recipient_id=recipient.id,
                        delivery_status="pending",
                    )
                )
                self.db.add(
                    NotificationJob(
                        user_id=recipient.id,
                        notification_type="sos_alert",
                        payload={
                            "title": sos_notif_title,
                            "body": sos_notif_body,
                            "data": sos_notif_data,
                            "sos_event_id": str(sos.id),
                            "sender_id": str(user_id),
                            "event_type": sos.event_type,
                            "is_stealth": sos.is_stealth,
                            "latitude": payload.latitude,
                            "longitude": payload.longitude,
                            "seen": False,
                        },
                    )
                )

            self.db.add(
                SosEventLog(
                    sos_event_id=sos.id,
                    actor_id=user_id,
                    event_action="sos.created",
                    metadata_json={
                        "event_type": sos.event_type,
                        "recipients_queued": len(recipient_users),
                    },
                )
            )
            self.db.add(
                AuditLog(
                    actor_id=user_id,
                    action="sos.created",
                    resource_type="sos_event",
                    resource_id=str(sos.id),
                )
            )
            await self.db.commit()
        except IntegrityError:
            await self.db.rollback()
            self.db.expunge_all()
            for _ in range(5):
                concurrent = await self.db.scalar(
                    select(SosEvent).where(SosEvent.id == payload.id)
                )
                if concurrent is not None:
                    if concurrent.user_id == user_id:
                        return self._to_response(concurrent), False
                    break
                await asyncio.sleep(0.02)
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Conflicting SOS event ID",
            )

        resp = self._to_response(sos)
        for recipient in recipient_users:
            await ws_manager.broadcast(
                channel=f"user:{recipient.id}",
                event_type="sos_alert",
                resource_id=str(sos.id),
                data={
                    "title": sos_notif_title,
                    "body": sos_notif_body,
                    "data": sos_notif_data,
                },
            )
        await ws_manager.broadcast(
            channel=f"sos:{sos.id}",
            event_type="sos.created",
            resource_id=str(sos.id),
            data=resp.model_dump(mode="json"),
        )
        await ws_manager.broadcast(
            channel="sos:live",
            event_type="sos.created",
            resource_id=str(sos.id),
            data=resp.model_dump(mode="json"),
        )
        return resp, True

    async def list_my_sos(self, user_id: uuid.UUID) -> list[SosResponse]:
        rows = (
            await self.db.scalars(
                select(SosEvent)
                .where(SosEvent.user_id == user_id)
                .order_by(SosEvent.created_at.desc())
                .limit(50)
            )
        ).all()
        return [self._to_response(r) for r in rows]

    async def get_sos(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        roles: list[str],
    ) -> SosResponse:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if not await self.can_access_sos(sos_id=sos_id, user_id=user_id, roles=roles):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to view SOS")
        return self._to_response(sos)

    async def append_location(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        payload: SosLocationUpdateRequest,
    ) -> SosLocationResponse:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if sos.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only SOS owner can push locations")
        if sos.status == "resolved":
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="SOS is already resolved")

        captured_at = self._validate_location_freshness(payload.captured_at, allow_stale=False)
        wkt = _to_wkt(payload.latitude, payload.longitude)
        sos.location = wkt
        sos.location_accuracy_m = payload.accuracy_meters
        sos.location_captured_at = captured_at

        loc_row = SosLocation(
            sos_event_id=sos.id,
            location=wkt,
            accuracy_meters=payload.accuracy_meters,
            captured_at=captured_at,
        )
        self.db.add(loc_row)
        await self.db.commit()
        await self.db.refresh(loc_row)

        out = SosLocationResponse(
            id=loc_row.id,
            sos_event_id=sos.id,
            latitude=payload.latitude,
            longitude=payload.longitude,
            accuracy_meters=payload.accuracy_meters,
            captured_at=captured_at,
            received_at=loc_row.received_at,
        )
        await ws_manager.broadcast(
            channel=f"sos:{sos.id}",
            event_type="sos.location.updated",
            resource_id=str(sos.id),
            data=out.model_dump(mode="json"),
        )
        return out

    async def list_locations(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        roles: list[str],
    ) -> list[SosLocationResponse]:
        if not await self.can_access_sos(sos_id=sos_id, user_id=user_id, roles=roles):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to view locations")
        rows = (
            await self.db.scalars(
                select(SosLocation)
                .where(SosLocation.sos_event_id == sos_id)
                .order_by(SosLocation.captured_at.desc())
                .limit(100)
            )
        ).all()
        out: list[SosLocationResponse] = []
        for r in rows:
            lat, lng = _parse_wkt(r.location)
            if lat is None or lng is None:
                continue
            out.append(
                SosLocationResponse(
                    id=r.id,
                    sos_event_id=r.sos_event_id,
                    latitude=lat,
                    longitude=lng,
                    accuracy_meters=r.accuracy_meters,
                    captured_at=r.captured_at,
                    received_at=r.received_at,
                )
            )
        return out

    async def acknowledge_sos(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        roles: list[str],
        note: Optional[str],
    ) -> SosResponse:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if not await self.can_access_sos(sos_id=sos_id, user_id=user_id, roles=roles):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to acknowledge")

        existing = await self.db.scalar(
            select(SosAcknowledgement).where(
                SosAcknowledgement.sos_event_id == sos_id,
                SosAcknowledgement.user_id == user_id,
            )
        )
        if existing is None:
            self.db.add(SosAcknowledgement(sos_event_id=sos_id, user_id=user_id, note=note))
        if sos.status not in ("resolved", "acknowledged"):
            sos.status = "acknowledged"
            sos.acknowledged_at = _utcnow()
        self.db.add(
            SosEventLog(
                sos_event_id=sos_id,
                actor_id=user_id,
                event_action="sos.acknowledged",
                metadata_json={"note": note} if note else {},
            )
        )
        await self.db.commit()
        resp = self._to_response(sos)
        await ws_manager.broadcast(
            channel=f"sos:{sos.id}",
            event_type="sos.status.updated",
            resource_id=str(sos.id),
            data=resp.model_dump(mode="json"),
        )
        if sos.user_id != user_id:
            acker = await self.db.get(User, user_id)
            acker_name = acker.display_name if acker else "Circle member"
            ack_payload = {
                "title": f"✅ {acker_name} acknowledged your SOS",
                "body": note or f"{acker_name} has seen your SOS and is responding.",
                "data": {
                    "type": "sos_acknowledged",
                    "sos_event_id": str(sos.id),
                    "user_id": str(user_id),
                    "display_name": acker_name,
                    "note": note,
                },
            }
            await ws_manager.broadcast(
                channel=f"user:{sos.user_id}",
                event_type="sos.acknowledged",
                resource_id=str(sos.id),
                data=ack_payload,
            )
        return resp

    async def resolve_sos(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        roles: list[str],
    ) -> SosResponse:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if sos.user_id != user_id and "admin" not in roles:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only owner or admin can resolve")
        sos.status = "resolved"
        sos.resolved_at = _utcnow()
        self.db.add(
            SosEventLog(
                sos_event_id=sos_id,
                actor_id=user_id,
                event_action="sos.resolved",
            )
        )
        await self.db.commit()
        resp = self._to_response(sos)
        await ws_manager.broadcast(
            channel=f"sos:{sos.id}",
            event_type="sos.resolved",
            resource_id=str(sos.id),
            data=resp.model_dump(mode="json"),
        )
        recipient_ids = list(
            (
                await self.db.scalars(
                    select(SosRecipient.recipient_id).where(SosRecipient.sos_event_id == sos.id)
                )
            ).all()
        )
        for rid in recipient_ids:
            await ws_manager.broadcast(
                channel=f"user:{rid}",
                event_type="sos.resolved",
                resource_id=str(sos.id),
                data=resp.model_dump(mode="json"),
            )
        return resp

    async def _enrich_sos(self, sos: SosEvent) -> dict[str, Any]:
        lat, lng = _parse_wkt(sos.location)
        sender = await self.db.get(User, sos.user_id)
        pref = await self.db.get(UserPreference, sos.user_id)
        profile_meta = ((pref.notification_preferences or {}).get("_profile", {}) if pref else {})
        acks = (
            await self.db.scalars(
                select(SosAcknowledgement)
                .where(SosAcknowledgement.sos_event_id == sos.id)
                .order_by(SosAcknowledgement.acknowledged_at.asc())
            )
        ).all()
        ack_user_ids = [a.user_id for a in acks]
        ack_users: dict[uuid.UUID, User] = {}
        if ack_user_ids:
            ack_users = {
                u.id: u
                for u in (await self.db.scalars(select(User).where(User.id.in_(ack_user_ids)))).all()
            }
        return {
            "id": str(sos.id),
            "user_id": str(sos.user_id),
            "event_type": sos.event_type,
            "status": sos.status,
            "latitude": lat,
            "longitude": lng,
            "accuracy_meters": sos.location_accuracy_m,
            "location_captured_at": sos.location_captured_at.isoformat() if sos.location_captured_at else None,
            "is_automatic": sos.is_automatic,
            "is_stealth": sos.is_stealth,
            "description": sos.description,
            "created_at": sos.created_at.isoformat(),
            "acknowledged_at": sos.acknowledged_at.isoformat() if sos.acknowledged_at else None,
            "resolved_at": sos.resolved_at.isoformat() if sos.resolved_at else None,
            "sender_name": sender.display_name if sender else "User",
            "sender_photo_url": sender.profile_image if sender else None,
            "sender_phone": sender.phone if sender else None,
            "sender_blood_group": profile_meta.get("blood_group"),
            "sender_emergency_note": profile_meta.get("emergency_note"),
            "acknowledgements": [
                {
                    "user_id": str(a.user_id),
                    "display_name": ack_users[a.user_id].display_name if a.user_id in ack_users else "Member",
                    "note": a.note,
                    "acknowledged_at": a.acknowledged_at.isoformat(),
                }
                for a in acks
            ],
        }

    async def list_circle_sos(
        self,
        *,
        user_id: uuid.UUID,
        active_only: bool = True,
    ) -> list[dict[str, Any]]:
        recipient_event_ids = set(
            (
                await self.db.scalars(
                    select(SosRecipient.sos_event_id).where(SosRecipient.recipient_id == user_id)
                )
            ).all()
        )
        circle_owner_ids = set(
            (
                await self.db.scalars(
                    select(TrustedCircle.owner_id)
                    .join(TrustedCircleMember, TrustedCircleMember.circle_id == TrustedCircle.id)
                    .where(
                        TrustedCircleMember.user_id == user_id,
                        TrustedCircleMember.invitation_status == "accepted",
                    )
                )
            ).all()
        )
        conditions = []
        if recipient_event_ids:
            conditions.append(SosEvent.id.in_(recipient_event_ids))
        if circle_owner_ids:
            conditions.append(SosEvent.user_id.in_(circle_owner_ids))
        if not conditions:
            return []

        stmt = select(SosEvent).where(SosEvent.user_id != user_id, or_(*conditions))
        if active_only:
            stmt = stmt.where(SosEvent.status != "resolved")
        rows = (await self.db.scalars(stmt.order_by(SosEvent.created_at.desc()).limit(30))).all()
        return [await self._enrich_sos(r) for r in rows]

    async def get_sos_detail(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        roles: list[str],
    ) -> dict[str, Any]:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if not await self.can_access_sos(sos_id=sos_id, user_id=user_id, roles=roles):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to view SOS")
        detail = await self._enrich_sos(sos)
        locs = await self.list_locations(sos_id=sos_id, user_id=user_id, roles=roles)
        detail["locations"] = [loc.model_dump(mode="json") for loc in locs]
        return detail

    async def create_share(
        self,
        *,
        sos_id: uuid.UUID,
        user_id: uuid.UUID,
        expires_in_minutes: int,
    ) -> SosShareResponse:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if sos.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only owner can create share link")

        plain_token = generate_opaque_token(24)
        expires_at = _utcnow() + timedelta(minutes=expires_in_minutes)
        share = SosShare(
            sos_event_id=sos_id,
            token_hash=hash_token(plain_token),
            expires_at=expires_at,
        )
        self.db.add(share)
        self.db.add(
            SosEventLog(
                sos_event_id=sos_id,
                actor_id=user_id,
                event_action="sos.share_created",
            )
        )
        await self.db.commit()
        return SosShareResponse(
            share_id=share.id,
            sos_event_id=sos_id,
            share_token=plain_token,
            expires_at=expires_at,
        )

    async def revoke_shares(self, *, sos_id: uuid.UUID, user_id: uuid.UUID) -> None:
        sos = await self.db.get(SosEvent, sos_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        if sos.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only owner can revoke shares")
        shares = (
            await self.db.scalars(
                select(SosShare).where(
                    SosShare.sos_event_id == sos_id,
                    SosShare.revoked_at.is_(None),
                )
            )
        ).all()
        now = _utcnow()
        for s in shares:
            s.revoked_at = now
        self.db.add(
            SosEventLog(
                sos_event_id=sos_id,
                actor_id=user_id,
                event_action="sos.share_revoked",
            )
        )
        await self.db.commit()

    async def get_public_share(self, token: str) -> PublicSosShareResponse:
        share = await self.db.scalar(
            select(SosShare).where(SosShare.token_hash == hash_token(token))
        )
        if share is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Share link not found")
        now = _utcnow()
        if share.revoked_at is not None or _as_utc(share.expires_at) <= now:
            raise HTTPException(
                status_code=status.HTTP_410_GONE,
                detail="Share link has expired or been revoked",
            )
        sos = await self.db.get(SosEvent, share.sos_event_id)
        if sos is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS not found")
        lat, lng = _parse_wkt(sos.location)
        return PublicSosShareResponse(
            sos_event_id=sos.id,
            status=sos.status,
            latitude=lat,
            longitude=lng,
            location_captured_at=sos.location_captured_at,
            expires_at=share.expires_at,
        )
