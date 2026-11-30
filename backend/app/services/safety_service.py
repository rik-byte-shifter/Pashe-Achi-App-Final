import uuid
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.core.security import decrypt_sensitive, encrypt_sensitive
from app.db.models import (
    AuditLog,
    CheckinSession,
    EvidenceAuditLog,
    EvidenceMetadata,
    RideSession,
    TrustedCircle,
    TrustedCircleMember,
)
from app.schemas.safety import (
    CheckinCreateRequest,
    CheckinResponse,
    EvidenceMetadataCreateRequest,
    EvidenceMetadataResponse,
    InviteResponse,
    RideCreateRequest,
    RideLocationRequest,
    RideResponse,
    ScreamEventRequest,
    TrustedCircleResponse,
)
from app.services.sos_service import _to_wkt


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

    async def list_circles(self, user_id: uuid.UUID) -> list[TrustedCircleResponse]:
        owned = (
            await self.db.scalars(select(TrustedCircle).where(TrustedCircle.owner_id == user_id))
        ).all()
        out: list[TrustedCircleResponse] = []
        for c in owned:
            members = list(
                (
                    await self.db.scalars(
                        select(TrustedCircleMember.user_id).where(
                            TrustedCircleMember.circle_id == c.id
                        )
                    )
                ).all()
            )
            out.append(
                TrustedCircleResponse(
                    id=c.id,
                    owner_id=c.owner_id,
                    name=c.name,
                    member_ids=members,
                    created_at=c.created_at,
                )
            )
        return out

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
        return InviteResponse(circle_id=circle_id, invite_token=token, expires_at=expires_at)

    async def join_circle(self, *, user_id: uuid.UUID, invite_token: str) -> TrustedCircleResponse:
        try:
            claims = jwt.decode(
                invite_token,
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

        self.db.add(
            TrustedCircleMember(
                circle_id=circle_id,
                user_id=user_id,
                invitation_status="accepted",
            )
        )
        try:
            await self.db.commit()
        except IntegrityError:
            await self.db.rollback()

        members = list(
            (
                await self.db.scalars(
                    select(TrustedCircleMember.user_id).where(
                        TrustedCircleMember.circle_id == circle_id
                    )
                )
            ).all()
        )
        return TrustedCircleResponse(
            id=circle.id,
            owner_id=circle.owner_id,
            name=circle.name,
            member_ids=members,
            created_at=circle.created_at,
        )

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
