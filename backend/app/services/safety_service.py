import uuid
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import HTTPException, status
from sqlalchemy import delete, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.core.security import decrypt_sensitive, encrypt_sensitive, generate_human_code
from app.db.models import (
    AuditLog,
    CheckinSession,
    EvidenceAuditLog,
    EvidenceMetadata,
    NotificationJob,
    RideSession,
    TrustedCircle,
    TrustedCircleMember,
    User,
    UserConnection,
    UserPreference,
)
from app.schemas.safety import (
    CheckinCreateRequest,
    CheckinResponse,
    CircleMemberInfo,
    CloseCircleOverviewResponse,
    EvidenceMetadataCreateRequest,
    EvidenceMetadataResponse,
    InviteResponse,
    JoinedCircleInfo,
    RideCreateRequest,
    RideLocationRequest,
    RideResponse,
    ScreamEventRequest,
    TrustedCircleResponse,
)
from app.services.sos_service import _to_wkt
from app.websocket.manager import ws_manager


# Short in-person invite codes -> (circle_id, expires_at). They live 10 minutes,
# so losing them on a server restart only means generating a new code.
_INVITE_CODES: dict[str, tuple[uuid.UUID, datetime]] = {}


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


class SafetyService:
    """Trusted circles, expiring QR invites, ride tracking, check-ins, and encrypted evidence metadata."""

    def __init__(self, db: AsyncSession) -> None:
        self.db = db
        self.settings = get_settings()

    async def create_circle(self, *, owner_id: uuid.UUID, name: str) -> TrustedCircleResponse:
        circle = TrustedCircle(owner_id=owner_id, name=name.strip())
        self.db.add(circle)
        await self.db.commit()
        await self.db.refresh(circle)
        return TrustedCircleResponse(
            id=circle.id,
            owner_id=circle.owner_id,
            name=circle.name,
            member_ids=[],
            created_at=circle.created_at,
        )

    async def _build_circle_response(self, circle: TrustedCircle) -> TrustedCircleResponse:
        member_ids = list(
            (
                await self.db.scalars(
                    select(TrustedCircleMember.user_id).where(
                        TrustedCircleMember.circle_id == circle.id,
                        TrustedCircleMember.invitation_status == "accepted",
                    )
                )
            ).all()
        )
        members: list[CircleMemberInfo] = []
        if member_ids:
            users = (
                await self.db.scalars(
                    select(User).where(User.id.in_(member_ids), User.account_status == "active")
                )
            ).all()
            prefs = (
                await self.db.scalars(select(UserPreference).where(UserPreference.user_id.in_(member_ids)))
            ).all()
            pref_map = {p.user_id: p for p in prefs}
            for u in users:
                pref = pref_map.get(u.id)
                presence = (pref.notification_preferences or {}).get("_presence", {}) if pref else {}
                lat = presence.get("latitude")
                lng = presence.get("longitude")
                members.append(
                    CircleMemberInfo(
                        user_id=u.id,
                        display_name=u.display_name,
                        email=u.email,
                        phone_number=u.phone,
                        photo_url=u.profile_image,
                        is_online=bool(presence.get("is_online", False)),
                        last_seen_at=presence.get("updated_at"),
                        latitude=float(lat) if isinstance(lat, (int, float)) else None,
                        longitude=float(lng) if isinstance(lng, (int, float)) else None,
                    )
                )
        return TrustedCircleResponse(
            id=circle.id,
            owner_id=circle.owner_id,
            name=circle.name,
            member_ids=member_ids,
            members=members,
            created_at=circle.created_at,
        )

    async def _get_or_create_default_circle(self, owner_id: uuid.UUID) -> TrustedCircle:
        circle = await self.db.scalar(
            select(TrustedCircle).where(TrustedCircle.owner_id == owner_id).order_by(TrustedCircle.created_at.asc())
        )
        if circle is None:
            circle = TrustedCircle(owner_id=owner_id, name="Close Circle")
            self.db.add(circle)
            await self.db.commit()
            await self.db.refresh(circle)
        return circle

    async def list_circles(self, user_id: uuid.UUID) -> list[TrustedCircleResponse]:
        owned = (
            await self.db.scalars(select(TrustedCircle).where(TrustedCircle.owner_id == user_id))
        ).all()
        return [await self._build_circle_response(c) for c in owned]

    async def get_circle_overview(self, user_id: uuid.UUID) -> CloseCircleOverviewResponse:
        my_circle = await self._get_or_create_default_circle(user_id)
        my_resp = await self._build_circle_response(my_circle)

        joined_rows = (
            await self.db.execute(
                select(TrustedCircle, TrustedCircleMember, User)
                .join(TrustedCircleMember, TrustedCircleMember.circle_id == TrustedCircle.id)
                .join(User, User.id == TrustedCircle.owner_id)
                .where(
                    TrustedCircleMember.user_id == user_id,
                    TrustedCircleMember.invitation_status == "accepted",
                    TrustedCircle.owner_id != user_id,
                    User.account_status == "active",
                )
            )
        ).all()

        owner_ids = [u.id for _, _, u in joined_rows]
        pref_map: dict[uuid.UUID, UserPreference] = {}
        if owner_ids:
            prefs = (
                await self.db.scalars(select(UserPreference).where(UserPreference.user_id.in_(owner_ids)))
            ).all()
            pref_map = {p.user_id: p for p in prefs}

        joined: list[JoinedCircleInfo] = []
        for circle, membership, owner in joined_rows:
            pref = pref_map.get(owner.id)
            presence = (pref.notification_preferences or {}).get("_presence", {}) if pref else {}
            joined.append(
                JoinedCircleInfo(
                    circle_id=circle.id,
                    name=circle.name,
                    owner_id=owner.id,
                    owner_name=owner.display_name,
                    owner_photo_url=owner.profile_image,
                    is_online=bool(presence.get("is_online", False)),
                    joined_at=membership.joined_at,
                )
            )
        return CloseCircleOverviewResponse(my_circle=my_resp, joined_circles=joined)

    async def add_circle_member(self, *, owner_id: uuid.UUID, member_user_id: uuid.UUID) -> TrustedCircleResponse:
        if member_user_id == owner_id:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot add yourself to Close Circle")
        target = await self.db.get(User, member_user_id)
        if target is None or target.account_status != "active":
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        conn = await self.db.scalar(
            select(UserConnection).where(
                UserConnection.status == "accepted",
                or_(
                    (UserConnection.requester_id == owner_id) & (UserConnection.addressee_id == member_user_id),
                    (UserConnection.requester_id == member_user_id) & (UserConnection.addressee_id == owner_id),
                ),
            )
        )
        if conn is None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Connect with this user first before adding to Close Circle",
            )

        circle = await self._get_or_create_default_circle(owner_id)
        existing = await self.db.scalar(
            select(TrustedCircleMember).where(
                TrustedCircleMember.circle_id == circle.id,
                TrustedCircleMember.user_id == member_user_id,
            )
        )
        if existing is None:
            self.db.add(
                TrustedCircleMember(
                    circle_id=circle.id,
                    user_id=member_user_id,
                    invitation_status="accepted",
                )
            )
            owner = await self.db.get(User, owner_id)
            owner_name = owner.display_name if owner else "Someone"
            notif_payload = {
                "title": "Added to Close Circle",
                "body": f"{owner_name} added you to their Close Circle. You will be notified if they trigger SOS.",
                "data": {
                    "type": "circle_added",
                    "circle_id": str(circle.id),
                    "owner_id": str(owner_id),
                    "owner_name": owner_name,
                },
                "seen": False,
            }
            self.db.add(
                NotificationJob(
                    user_id=member_user_id,
                    notification_type="circle_added",
                    payload=notif_payload,
                    status="pending",
                )
            )
            await self.db.commit()
            await ws_manager.broadcast(
                channel=f"user:{member_user_id}",
                event_type="circle_added",
                resource_id=str(circle.id),
                data=notif_payload,
            )
        else:
            existing.invitation_status = "accepted"
            await self.db.commit()
        return await self._build_circle_response(circle)

    async def remove_circle_member(self, *, owner_id: uuid.UUID, member_user_id: uuid.UUID) -> TrustedCircleResponse:
        circle = await self._get_or_create_default_circle(owner_id)
        await self.db.execute(
            delete(TrustedCircleMember).where(
                TrustedCircleMember.circle_id == circle.id,
                TrustedCircleMember.user_id == member_user_id,
            )
        )
        await self.db.commit()
        return await self._build_circle_response(circle)

    async def leave_circle(self, *, circle_id: uuid.UUID, user_id: uuid.UUID) -> None:
        await self.db.execute(
            delete(TrustedCircleMember).where(
                TrustedCircleMember.circle_id == circle_id,
                TrustedCircleMember.user_id == user_id,
            )
        )
        await self.db.commit()

    async def create_invite(
        self,
        *,
        circle_id: uuid.UUID,
        owner_id: uuid.UUID,
        expires_in_minutes: int,
    ) -> InviteResponse:
        circle = await self.db.get(TrustedCircle, circle_id)
        if circle is None or circle.owner_id != owner_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not circle owner")
        now = _utcnow()
        expires_at = now + timedelta(minutes=expires_in_minutes)
        token = jwt.encode(
            {
                "purpose": "circle_invite",
                "cid": str(circle_id),
                "oid": str(owner_id),
                "iat": int(now.timestamp()),
                "exp": int(expires_at.timestamp()),
            },
            self.settings.jwt_secret_key,
            algorithm="HS256",
        )
        for code, (_, code_expiry) in list(_INVITE_CODES.items()):
            if code_expiry <= now:
                _INVITE_CODES.pop(code, None)
        invite_code = generate_human_code(8)
        _INVITE_CODES[invite_code] = (circle_id, expires_at)
        return InviteResponse(
            circle_id=circle_id,
            invite_token=token,
            invite_code=invite_code,
            expires_at=expires_at,
        )

    async def join_circle(self, *, user_id: uuid.UUID, invite_token: str) -> TrustedCircleResponse:
        raw = invite_token.strip()
        if raw.lower().startswith("pashe-circle:"):
            raw = raw.split(":", 1)[1].strip()
        short = raw.replace("-", "").replace(" ", "").upper()
        if len(short) <= 12:
            entry = _INVITE_CODES.get(short)
            if entry is None or entry[1] <= _utcnow():
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Invalid or expired circle invitation",
                )
            circle_id = entry[0]
        else:
            try:
                claims = jwt.decode(
                    raw,
                    self.settings.jwt_secret_key,
                    algorithms=["HS256"],
                    options={"require": ["purpose", "cid", "exp"]},
                )
            except jwt.PyJWTError as exc:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Invalid or expired circle invitation",
                ) from exc

            if claims.get("purpose") != "circle_invite":
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid invitation type")
            circle_id = uuid.UUID(claims["cid"])

        circle = await self.db.get(TrustedCircle, circle_id)
        if circle is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Circle not found")
        if circle.owner_id == user_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="This is your own circle invite. Share it with someone else.",
            )

        existing_member = await self.db.scalar(
            select(TrustedCircleMember).where(
                TrustedCircleMember.circle_id == circle_id,
                TrustedCircleMember.user_id == user_id,
            )
        )
        if existing_member is None:
            self.db.add(
                TrustedCircleMember(
                    circle_id=circle_id,
                    user_id=user_id,
                    invitation_status="accepted",
                )
            )
        else:
            existing_member.invitation_status = "accepted"
        await self.db.commit()

        # Ensure an accepted UserConnection also exists between circle owner and joiner
        if circle.owner_id != user_id:
            existing_conn = await self.db.scalar(
                select(UserConnection).where(
                    or_(
                        (UserConnection.requester_id == circle.owner_id) & (UserConnection.addressee_id == user_id),
                        (UserConnection.requester_id == user_id) & (UserConnection.addressee_id == circle.owner_id),
                    )
                )
            )
            if existing_conn is None:
                self.db.add(
                    UserConnection(
                        requester_id=circle.owner_id,
                        addressee_id=user_id,
                        status="accepted",
                    )
                )
                await self.db.commit()
            elif existing_conn.status != "accepted":
                existing_conn.status = "accepted"
                await self.db.commit()

            joiner = await self.db.get(User, user_id)
            joiner_name = joiner.display_name if joiner else "Someone"
            await ws_manager.broadcast(
                channel=f"user:{circle.owner_id}",
                event_type="notification",
                resource_id=str(circle.id),
                data={
                    "title": f"{joiner_name} joined your Close Circle",
                    "body": f"{joiner_name} will now get your SOS alerts and live location.",
                    "data": {"type": "circle_added", "circle_id": str(circle.id), "user_id": str(user_id)},
                },
            )

        return await self._build_circle_response(circle)

    async def start_checkin(self, *, user_id: uuid.UUID, payload: CheckinCreateRequest) -> CheckinResponse:
        row = CheckinSession(
            user_id=user_id,
            due_at=payload.due_at,
            status="active",
            note=payload.note,
        )
        self.db.add(row)
        await self.db.commit()
        await self.db.refresh(row)
        return CheckinResponse(
            id=row.id,
            user_id=row.user_id,
            due_at=row.due_at,
            status=row.status,
            note=row.note,
            created_at=row.created_at,
            escalated_at=row.escalated_at,
        )

    async def update_checkin_status(
        self,
        *,
        checkin_id: uuid.UUID,
        user_id: uuid.UUID,
        new_status: str,
    ) -> CheckinResponse:
        row = await self.db.get(CheckinSession, checkin_id)
        if row is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Check-in not found")
        if row.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not check-in owner")
        row.status = new_status
        await self.db.commit()
        return CheckinResponse(
            id=row.id,
            user_id=row.user_id,
            due_at=row.due_at,
            status=row.status,
            note=row.note,
            created_at=row.created_at,
            escalated_at=row.escalated_at,
        )

    async def start_ride(self, *, user_id: uuid.UUID, payload: RideCreateRequest) -> RideResponse:
        loc = (
            _to_wkt(payload.latitude, payload.longitude)
            if payload.latitude is not None and payload.longitude is not None
            else None
        )
        ride = RideSession(
            user_id=user_id,
            vehicle_type=payload.vehicle_type,
            vehicle_info=payload.vehicle_info,
            destination=payload.destination,
            last_location=loc,
            status="active",
        )
        self.db.add(ride)
        await self.db.commit()
        await self.db.refresh(ride)
        return RideResponse(
            id=ride.id,
            user_id=ride.user_id,
            vehicle_type=ride.vehicle_type,
            vehicle_info=ride.vehicle_info,
            destination=ride.destination,
            status=ride.status,
            started_at=ride.started_at,
            ended_at=ride.ended_at,
        )

    async def update_ride_location(
        self,
        *,
        ride_id: uuid.UUID,
        user_id: uuid.UUID,
        payload: RideLocationRequest,
    ) -> RideResponse:
        ride = await self.db.get(RideSession, ride_id)
        if ride is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Ride not found")
        if ride.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not ride owner")
        ride.last_location = _to_wkt(payload.latitude, payload.longitude)
        await self.db.commit()
        return RideResponse(
            id=ride.id,
            user_id=ride.user_id,
            vehicle_type=ride.vehicle_type,
            vehicle_info=ride.vehicle_info,
            destination=ride.destination,
            status=ride.status,
            started_at=ride.started_at,
            ended_at=ride.ended_at,
        )

    async def complete_ride(self, *, ride_id: uuid.UUID, user_id: uuid.UUID) -> RideResponse:
        ride = await self.db.get(RideSession, ride_id)
        if ride is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Ride not found")
        if ride.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not ride owner")
        ride.status = "completed"
        ride.ended_at = _utcnow()
        await self.db.commit()
        return RideResponse(
            id=ride.id,
            user_id=ride.user_id,
            vehicle_type=ride.vehicle_type,
            vehicle_info=ride.vehicle_info,
            destination=ride.destination,
            status=ride.status,
            started_at=ride.started_at,
            ended_at=ride.ended_at,
        )

    async def record_evidence_metadata(
        self,
        *,
        user_id: uuid.UUID,
        payload: EvidenceMetadataCreateRequest,
    ) -> EvidenceMetadataResponse:
        loc = (
            _to_wkt(payload.latitude, payload.longitude)
            if payload.latitude is not None and payload.longitude is not None
            else None
        )
        # Encrypt object reference at rest; never expose predictable public URLs.
        enc_ref = encrypt_sensitive(payload.encrypted_object_ref)
        ev = EvidenceMetadata(
            owner_id=user_id,
            kind=payload.kind,
            encrypted_object_ref=enc_ref,
            sha256_checksum=payload.sha256_checksum,
            chain_hash=payload.chain_hash,
            captured_location=loc,
        )
        self.db.add(ev)
        await self.db.flush()
        self.db.add(
            EvidenceAuditLog(
                evidence_id=ev.id,
                actor_id=user_id,
                action="evidence.created",
                details={"kind": payload.kind},
            )
        )
        await self.db.commit()
        await self.db.refresh(ev)
        return EvidenceMetadataResponse(
            id=ev.id,
            kind=ev.kind,
            encrypted_object_ref=payload.encrypted_object_ref,
            sha256_checksum=ev.sha256_checksum,
            chain_hash=ev.chain_hash,
            created_at=ev.created_at,
        )

    async def list_evidence_metadata(self, user_id: uuid.UUID) -> list[EvidenceMetadataResponse]:
        rows = (
            await self.db.scalars(
                select(EvidenceMetadata)
                .where(EvidenceMetadata.owner_id == user_id)
                .order_by(EvidenceMetadata.created_at.desc())
            )
        ).all()
        return [
            EvidenceMetadataResponse(
                id=r.id,
                kind=r.kind,
                encrypted_object_ref=decrypt_sensitive(r.encrypted_object_ref),
                sha256_checksum=r.sha256_checksum,
                chain_hash=r.chain_hash,
                created_at=r.created_at,
            )
            for r in rows
        ]

    async def record_scream_event(self, *, user_id: uuid.UUID, payload: ScreamEventRequest) -> None:
        self.db.add(
            AuditLog(
                actor_id=user_id,
                action="safety.scream_detected",
                resource_type="user",
                resource_id=str(user_id),
                details={"confidence": payload.confidence, "source": payload.source},
            )
        )
        await self.db.commit()
