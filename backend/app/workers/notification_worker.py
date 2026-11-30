import uuid
from datetime import datetime, timedelta, timezone

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import decrypt_sensitive
from app.db.models import (
    NotificationAttempt,
    NotificationJob,
    PushSubscription,
    SosEvent,
    SosRecipient,
)
from app.integrations.push import PushProvider


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _as_utc(dt: datetime) -> datetime:
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=timezone.utc)


def backoff_delay_seconds(attempt: int, base_seconds: int = 15, max_seconds: int = 900) -> int:
    """Exponential backoff: 15s, 30s, 60s, 120s ... capped at 15 min."""
    return min(max_seconds, base_seconds * (2 ** max(0, attempt - 1)))


class NotificationWorker:
    """Processes pending notification_jobs outbox rows with exponential backoff."""

    def __init__(
        self,
        db: AsyncSession,
        push_provider: PushProvider,
        max_attempts: int = 5,
    ) -> None:
        self.db = db
        self.push_provider = push_provider
        self.max_attempts = max_attempts

    async def process_due_jobs(self, limit: int = 50) -> dict[str, int]:
        now = _utcnow()
        jobs = (
            await self.db.scalars(
                select(NotificationJob)
                .where(
                    NotificationJob.status == "pending",
                    NotificationJob.next_attempt_at <= now,
                )
                .order_by(NotificationJob.next_attempt_at.asc())
                .limit(limit)
            )
        ).all()

        stats = {"processed": 0, "accepted": 0, "retried": 0, "failed": 0}
        for job in jobs:
            if _as_utc(job.next_attempt_at) > now:
                continue
            stats["processed"] += 1
            job.attempts += 1

            sub = await self.db.scalar(
                select(PushSubscription).where(
                    PushSubscription.user_id == job.user_id,
                    PushSubscription.provider == "unifiedpush",
                )
            )
            endpoint = (
                decrypt_sensitive(sub.endpoint_encrypted)
                if sub is not None and sub.endpoint_encrypted
                else None
            )

            result = await self.push_provider.send(
                user_id=str(job.user_id),
                endpoint=endpoint,
                payload=job.payload,
            )

            self.db.add(
                NotificationAttempt(
                    job_id=job.id,
                    channel=result.channel,
                    status="accepted" if result.accepted else "failed",
                    error_message=result.error,
                )
            )

            sos_id_raw = job.payload.get("sos_event_id")
            sos_id = uuid.UUID(sos_id_raw) if sos_id_raw else None

            if result.accepted:
                job.status = "accepted"
                stats["accepted"] += 1
                if sos_id is not None:
                    await self._mark_sos_accepted(sos_id=sos_id, recipient_id=job.user_id)
            elif job.attempts >= self.max_attempts:
                job.status = "failed"
                stats["failed"] += 1
                if sos_id is not None:
                    await self._mark_sos_failed(sos_id=sos_id, recipient_id=job.user_id)
            else:
                delay = backoff_delay_seconds(job.attempts)
                job.next_attempt_at = now + timedelta(seconds=delay)
                stats["retried"] += 1

        await self.db.commit()
        return stats

    async def _mark_sos_accepted(self, *, sos_id: uuid.UUID, recipient_id: uuid.UUID) -> None:
        recipient = await self.db.scalar(
            select(SosRecipient).where(
                SosRecipient.sos_event_id == sos_id,
                SosRecipient.recipient_id == recipient_id,
            )
        )
        if recipient is not None:
            recipient.delivery_status = "accepted"
        sos = await self.db.get(SosEvent, sos_id)
        if sos is not None and sos.status in ("received_by_server", "notification_pending"):
            sos.status = "notification_accepted"

    async def _mark_sos_failed(self, *, sos_id: uuid.UUID, recipient_id: uuid.UUID) -> None:
        recipient = await self.db.scalar(
            select(SosRecipient).where(
                SosRecipient.sos_event_id == sos_id,
                SosRecipient.recipient_id == recipient_id,
            )
        )
        if recipient is not None:
            recipient.delivery_status = "failed"
        sos = await self.db.get(SosEvent, sos_id)
        if sos is not None and sos.status in ("received_by_server", "notification_pending"):
            sos.status = "failed"
