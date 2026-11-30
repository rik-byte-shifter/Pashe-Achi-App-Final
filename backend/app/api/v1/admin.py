import uuid
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_admin, require_moderator
from app.db.models import (
    AuditLog,
    DangerAlert,
    NotificationJob,
    SosEvent,
    User,
    UserRole,
)
from app.db.session import check_db_health, get_db
from app.schemas.community import AlertResponse, ModerationDecisionRequest
from app.schemas.sos import SosResponse
from app.services.alert_service import AlertService
from app.services.sos_service import _parse_wkt

router = APIRouter(prefix="/admin", tags=["admin"])


class AdminUserRoleUpdate(BaseModel):
    role: Literal["user", "moderator", "admin"]
    action: Literal["grant", "revoke"] = "grant"


class AdminUserStatusUpdate(BaseModel):
    account_status: Literal["active", "suspended"]
    reason: Optional[str] = Field(default=None, max_length=250)


@router.get("/ping")
async def admin_ping(current: AuthenticatedUser = Depends(require_admin)) -> dict:
    return {"status": "ok", "admin_id": str(current.user.id), "roles": current.roles}


@router.get("/moderation/ping")
async def moderator_ping(current: AuthenticatedUser = Depends(require_moderator)) -> dict:
    return {"status": "ok", "moderator_id": str(current.user.id), "roles": current.roles}


@router.get("/overview")
async def admin_overview(
    current: AuthenticatedUser = Depends(require_moderator),
    db: AsyncSession = Depends(get_db),
) -> dict:
    active_sos = await db.scalar(
        select(func.count()).where(SosEvent.status != "resolved")
    )
    resolved_sos = await db.scalar(
        select(func.count()).where(SosEvent.status == "resolved")
    )
    pending_alerts = await db.scalar(
        select(func.count()).where(DangerAlert.status.in_(["pending", "held"]))
    )
    active_alerts = await db.scalar(
        select(func.count()).where(DangerAlert.status == "active")
    )
    total_users = await db.scalar(select(func.count()).select_from(User))
    pending_jobs = await db.scalar(
        select(func.count()).where(NotificationJob.status == "pending")
    )
    return {
        "active_sos": int(active_sos or 0),
        "resolved_sos": int(resolved_sos or 0),
        "pending_alerts": int(pending_alerts or 0),
        "active_alerts": int(active_alerts or 0),
        "total_users": int(total_users or 0),
        "pending_notifications": int(pending_jobs or 0),
    }


@router.get("/sos", response_model=list[SosResponse])
async def admin_list_sos(
    view: Literal["live", "history", "all"] = Query(default="live"),
    limit: int = Query(default=25, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_moderator),
    db: AsyncSession = Depends(get_db),
) -> list[SosResponse]:
    stmt = select(SosEvent)
    if view == "live":
        stmt = stmt.where(SosEvent.status != "resolved")
    elif view == "history":
        stmt = stmt.where(SosEvent.status == "resolved")
    rows = (
        await db.scalars(stmt.order_by(SosEvent.created_at.desc()).offset(offset).limit(limit))
    ).all()
    out: list[SosResponse] = []
    for sos in rows:
        lat, lng = _parse_wkt(sos.location)
        out.append(
            SosResponse(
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
        )
    return out


@router.get("/alerts", response_model=list[AlertResponse])
async def admin_list_alerts(
    limit: int = Query(default=25, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_moderator),
    db: AsyncSession = Depends(get_db),
) -> list[AlertResponse]:
    rows = (
        await db.scalars(
            select(DangerAlert).order_by(DangerAlert.created_at.desc()).offset(offset).limit(limit)
        )
    ).all()
    svc = AlertService(db)
    return [await svc._to_response(a) for a in rows]


@router.get("/alerts/pending", response_model=list[AlertResponse])
async def pending_alerts(
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_moderator),
    db: AsyncSession = Depends(get_db),
) -> list[AlertResponse]:
    return await AlertService(db).list_pending_moderation(limit=limit, offset=offset)


@router.post("/alerts/{alert_id}/{decision}", response_model=AlertResponse)
async def moderate_alert(
    alert_id: uuid.UUID,
    decision: Literal["approve", "reject", "resolve"],
    payload: ModerationDecisionRequest | None = None,
    current: AuthenticatedUser = Depends(require_moderator),
    db: AsyncSession = Depends(get_db),
) -> AlertResponse:
    return await AlertService(db).moderate_alert(
        alert_id=alert_id,
        moderator_id=current.user.id,
        decision=decision,
        reason=payload.reason if payload else None,
    )


@router.get("/users")
async def admin_list_users(
    limit: int = Query(default=25, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    users = (
        await db.scalars(
            select(User).order_by(User.created_at.desc()).offset(offset).limit(limit)
        )
    ).all()
    out: list[dict] = []
    for u in users:
        roles = list((await db.scalars(select(UserRole.role).where(UserRole.user_id == u.id))).all())
        out.append(
            {
                "id": str(u.id),
                "email": u.email,
                "display_name": u.display_name,
                "account_status": u.account_status,
                "email_verified": u.email_verified,
                "roles": roles or ["user"],
                "created_at": u.created_at.isoformat(),
            }
        )
    return out


@router.post("/users/{user_id}/roles")
async def admin_update_user_role(
    user_id: uuid.UUID,
    payload: AdminUserRoleUpdate,
    current: AuthenticatedUser = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
) -> dict:
    target = await db.get(User, user_id)
    if target is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    existing = await db.scalar(
        select(UserRole).where(UserRole.user_id == user_id, UserRole.role == payload.role)
    )
    if payload.action == "grant" and existing is None:
        db.add(UserRole(user_id=user_id, role=payload.role))
    elif payload.action == "revoke" and existing is not None:
        if user_id == current.user.id and payload.role == "admin":
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot revoke your own admin role")
        await db.delete(existing)

    db.add(
        AuditLog(
            actor_id=current.user.id,
            action=f"admin.role_{payload.action}",
            resource_type="user",
            resource_id=str(user_id),
            details={"role": payload.role},
        )
    )
    await db.commit()
    roles = list((await db.scalars(select(UserRole.role).where(UserRole.user_id == user_id))).all())
    return {"user_id": str(user_id), "roles": roles}


@router.patch("/users/{user_id}/status")
async def admin_update_user_status(
    user_id: uuid.UUID,
    payload: AdminUserStatusUpdate,
    current: AuthenticatedUser = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
) -> dict:
    target = await db.get(User, user_id)
    if target is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    if target.id == current.user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot suspend yourself")
    target.account_status = payload.account_status
    db.add(
        AuditLog(
            actor_id=current.user.id,
            action="admin.user_status_updated",
            resource_type="user",
            resource_id=str(user_id),
            details={"account_status": payload.account_status, "reason": payload.reason},
        )
    )
    await db.commit()
    return {"user_id": str(user_id), "account_status": target.account_status}


@router.get("/audit-logs")
async def admin_audit_logs(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    rows = (
        await db.scalars(
            select(AuditLog).order_by(AuditLog.created_at.desc()).offset(offset).limit(limit)
        )
    ).all()
    return [
        {
            "id": r.id,
            "actor_id": str(r.actor_id) if r.actor_id else None,
            "action": r.action,
            "resource_type": r.resource_type,
            "resource_id": r.resource_id,
            "details": r.details,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows
    ]


@router.get("/system-health")
async def admin_system_health(
    current: AuthenticatedUser = Depends(require_moderator),
    db: AsyncSession = Depends(get_db),
) -> dict:
    try:
        db_health = await check_db_health()
    except Exception as exc:
        db_health = {"status": "unavailable", "error": str(exc)}
    return {
        "api": "ok",
        "database": db_health,
    }
