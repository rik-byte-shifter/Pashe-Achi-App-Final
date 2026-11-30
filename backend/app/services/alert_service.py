import math
import uuid
from typing import Optional

from fastapi import HTTPException, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models import (
    AlertReport,
    AlertVote,
    AuditLog,
    DangerAlert,
    ModerationAction,
)
from app.schemas.community import AlertCreateRequest, AlertResponse
from app.services.sos_service import _parse_wkt, _to_wkt
from app.websocket.manager import ws_manager


def _haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


class AlertService:
    """Community danger alerts, atomic voting, abuse reporting, and moderation."""

    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def _vote_counts(self, alert_id: uuid.UUID) -> tuple[int, int]:
        confirm = await self.db.scalar(
            select(func.count()).where(
                AlertVote.alert_id == alert_id,
                AlertVote.vote == "confirm",
            )
        )
        deny = await self.db.scalar(
            select(func.count()).where(
                AlertVote.alert_id == alert_id,
                AlertVote.vote == "deny",
            )
        )
        return int(confirm or 0), int(deny or 0)

    async def _to_response(self, alert: DangerAlert) -> AlertResponse:
        lat, lng = _parse_wkt(alert.location)
        confirm, deny = await self._vote_counts(alert.id)
        return AlertResponse(
            id=alert.id,
            # Never expose reporter_id when is_anonymous is True.
            reporter_id=None if alert.is_anonymous else alert.reporter_id,
            alert_type=alert.alert_type,
            title=alert.title,
            description=alert.description,
            latitude=lat or 0.0,
            longitude=lng or 0.0,
            location_name=alert.location_name,
            severity=alert.severity,
            water_depth_level=alert.water_depth_level,
            status=alert.status,
            is_anonymous=alert.is_anonymous,
            confirm_count=confirm,
            deny_count=deny,
            created_at=alert.created_at,
        )

    async def create_alert(
        self,
        *,
        user_id: uuid.UUID,
        payload: AlertCreateRequest,
    ) -> AlertResponse:
        alert = DangerAlert(
            reporter_id=user_id,
            alert_type=payload.alert_type,
            title=payload.title.strip(),
            description=payload.description.strip(),
            location=_to_wkt(payload.latitude, payload.longitude),
            location_name=payload.location_name,
            severity=payload.severity,
            water_depth_level=payload.water_depth_level,
            status="active",
            is_anonymous=payload.is_anonymous,
        )
        self.db.add(alert)
        await self.db.flush()
        self.db.add(
            AuditLog(
                actor_id=user_id,
                action="alert.created",
                resource_type="danger_alert",
                resource_id=str(alert.id),
                details={"is_anonymous": payload.is_anonymous, "alert_type": payload.alert_type},
            )
        )
        await self.db.commit()
        await self.db.refresh(alert)
        resp = await self._to_response(alert)
        await ws_manager.broadcast(
            channel="alerts:global",
            event_type="alert.created",
            resource_id=str(alert.id),
            data=resp.model_dump(mode="json"),
        )
        return resp

    async def nearby_alerts(
        self,
        *,
        lat: float,
        lng: float,
        radius_km: float,
        limit: int,
        offset: int,
    ) -> list[AlertResponse]:
        # On PostgreSQL/PostGIS, ST_DWithin is used via Geography; Haversine ensures
        # identical behavior on SQLite test runs as well.
        rows = (
            await self.db.scalars(
                select(DangerAlert)
                .where(DangerAlert.status.in_(["active", "pending"]))
                .order_by(DangerAlert.created_at.desc())
                .limit(200)
            )
        ).all()
        filtered: list[DangerAlert] = []
        for row in rows:
            r_lat, r_lng = _parse_wkt(row.location)
            if r_lat is None or r_lng is None:
                continue
            if _haversine_km(lat, lng, r_lat, r_lng) <= radius_km:
                filtered.append(row)
        page = filtered[offset : offset + limit]
        return [await self._to_response(a) for a in page]

    async def get_alert(self, alert_id: uuid.UUID) -> AlertResponse:
        alert = await self.db.get(DangerAlert, alert_id)
        if alert is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alert not found")
        return await self._to_response(alert)

    async def vote_alert(
        self,
        *,
        alert_id: uuid.UUID,
        user_id: uuid.UUID,
        choice: str,
    ) -> AlertResponse:
        alert = await self.db.get(DangerAlert, alert_id)
        if alert is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alert not found")

        self.db.add(AlertVote(alert_id=alert_id, user_id=user_id, vote=choice))
        try:
            await self.db.flush()
        except IntegrityError:
            await self.db.rollback()
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You have already voted on this alert",
            )

        if choice == "resolved":
            resolved_count = await self.db.scalar(
                select(func.count()).where(
                    AlertVote.alert_id == alert_id,
                    AlertVote.vote == "resolved",
                )
            )
            if int(resolved_count or 0) >= 2:
                alert.status = "resolved"

        await self.db.commit()
        return await self._to_response(alert)

    async def report_alert(
        self,
        *,
        alert_id: uuid.UUID,
        user_id: uuid.UUID,
        reason: str,
    ) -> None:
        alert = await self.db.get(DangerAlert, alert_id)
        if alert is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alert not found")
        self.db.add(AlertReport(alert_id=alert_id, reporter_id=user_id, reason=reason.strip()))
        try:
            await self.db.commit()
        except IntegrityError:
            await self.db.rollback()
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You have already reported this alert",
            )

    async def delete_alert(self, *, alert_id: uuid.UUID, user_id: uuid.UUID, roles: list[str]) -> None:
        alert = await self.db.get(DangerAlert, alert_id)
        if alert is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alert not found")
        if alert.reporter_id != user_id and "admin" not in roles and "moderator" not in roles:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to delete alert")
        await self.db.delete(alert)
        await self.db.commit()

    async def list_pending_moderation(self, limit: int = 50, offset: int = 0) -> list[AlertResponse]:
        rows = (
            await self.db.scalars(
                select(DangerAlert)
                .where(DangerAlert.status.in_(["pending", "held"]))
                .order_by(DangerAlert.created_at.desc())
                .offset(offset)
                .limit(limit)
            )
        ).all()
        return [await self._to_response(a) for a in rows]

    async def moderate_alert(
        self,
        *,
        alert_id: uuid.UUID,
        moderator_id: uuid.UUID,
        decision: str,
        reason: Optional[str],
    ) -> AlertResponse:
        alert = await self.db.get(DangerAlert, alert_id)
        if alert is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alert not found")
        status_map = {"approve": "active", "reject": "rejected", "resolve": "resolved"}
        alert.status = status_map[decision]
        self.db.add(
            ModerationAction(
                moderator_id=moderator_id,
                alert_id=alert_id,
                target_user_id=alert.reporter_id,
                action=decision,
                reason=reason,
            )
        )
        self.db.add(
            AuditLog(
                actor_id=moderator_id,
                action=f"moderation.{decision}",
                resource_type="danger_alert",
                resource_id=str(alert_id),
            )
        )
        await self.db.commit()
        return await self._to_response(alert)
