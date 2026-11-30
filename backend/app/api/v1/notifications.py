import uuid
from datetime import datetime, timezone
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.core.security import encrypt_sensitive
from app.db.models import BlockedUser, Device, NotificationJob, PushSubscription
from app.db.session import get_db
from app.schemas.auth import MessageResponse

router = APIRouter(prefix="/notifications", tags=["notifications"])


class NotificationCreateRequest(BaseModel):
    target_user_id: uuid.UUID
    title: str = Field(min_length=1, max_length=140)
    body: str = Field(min_length=1, max_length=500)
    data: dict[str, Any] = Field(default_factory=dict)


class PushSubscriptionRequest(BaseModel):
    provider: str = Field(default="unifiedpush", pattern="^(unifiedpush|websocket_only)$")
    endpoint: str | None = Field(default=None, max_length=1024)
    public_key: str | None = Field(default=None, max_length=1024)
    device_fingerprint: str = Field(default="default-android", min_length=1, max_length=128)
    platform: str = Field(default="android", pattern="^(android|ios|web)$")


@router.get("")
async def list_notifications(
    limit: int = Query(default=50, ge=1, le=100),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict[str, Any]]:
    jobs = (
        await db.scalars(
            select(NotificationJob)
            .where(NotificationJob.user_id == current.user.id)
            .order_by(NotificationJob.created_at.desc())
            .limit(limit)
        )
    ).all()
    items: list[dict[str, Any]] = []
    for job in jobs:
        payload = dict(job.payload or {})
        items.append(
            {
                "id": str(job.id),
                "type": job.notification_type,
                "title": payload.get("title", "Notification"),
                "body": payload.get("body", ""),
                "data": payload.get("data", {}),
                "seen": bool(payload.get("seen", False)),
                "status": job.status,
                "created_at": job.created_at.isoformat(),
            }
        )
    return items


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_notification(
    payload: NotificationCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    blocked = await db.scalar(
        select(BlockedUser).where(
            or_(
                (BlockedUser.blocker_id == payload.target_user_id)
                & (BlockedUser.blocked_id == current.user.id),
                (BlockedUser.blocker_id == current.user.id)
                & (BlockedUser.blocked_id == payload.target_user_id),
            )
        )
    )
    if blocked is not None:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Notification blocked")

    job = NotificationJob(
        user_id=payload.target_user_id,
        notification_type=str(payload.data.get("type") or "in_app"),
        payload={
            "title": payload.title,
            "body": payload.body,
            "data": payload.data,
            "sender_id": str(current.user.id),
            "seen": False,
        },
        status="pending",
    )
    db.add(job)
    await db.commit()
    await db.refresh(job)
    return {"id": str(job.id), "status": job.status}


@router.post("/{notification_id}/read", response_model=MessageResponse)
async def mark_notification_read(
    notification_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    job = await db.get(NotificationJob, notification_id)
    if job is None or job.user_id != current.user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Notification not found")
    updated = dict(job.payload or {})
    updated["seen"] = True
    updated["seen_at"] = datetime.now(timezone.utc).isoformat()
    job.payload = updated
    if job.status == "pending":
        job.status = "accepted"
    await db.commit()
    return MessageResponse(message="Notification marked as read")


@router.post("/subscriptions", status_code=status.HTTP_201_CREATED)
async def register_push_subscription(
    payload: PushSubscriptionRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    device = await db.scalar(
        select(Device).where(
            Device.user_id == current.user.id,
            Device.device_fingerprint == payload.device_fingerprint,
        )
    )
    if device is None:
        device = Device(
            user_id=current.user.id,
            device_fingerprint=payload.device_fingerprint,
            platform=payload.platform,
        )
        db.add(device)
        await db.flush()

    sub = await db.scalar(
        select(PushSubscription).where(
            PushSubscription.user_id == current.user.id,
            PushSubscription.device_id == device.id,
            PushSubscription.provider == payload.provider,
        )
    )
    enc_endpoint = encrypt_sensitive(payload.endpoint) if payload.endpoint else None
    enc_key = encrypt_sensitive(payload.public_key) if payload.public_key else None
    if sub is None:
        sub = PushSubscription(
            user_id=current.user.id,
            device_id=device.id,
            provider=payload.provider,
            endpoint_encrypted=enc_endpoint,
            public_key_encrypted=enc_key,
            last_seen_at=datetime.now(timezone.utc),
        )
        db.add(sub)
    else:
        sub.endpoint_encrypted = enc_endpoint
        sub.public_key_encrypted = enc_key
        sub.last_seen_at = datetime.now(timezone.utc)

    await db.commit()
    await db.refresh(sub)
    return {"id": str(sub.id), "provider": sub.provider}
