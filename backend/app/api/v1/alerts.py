import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.core.rate_limit import rate_limit_auth_write
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.schemas.community import (
    AlertCreateRequest,
    AlertReportRequest,
    AlertResponse,
    AlertVoteRequest,
)
from app.services.alert_service import AlertService

router = APIRouter(prefix="/alerts", tags=["alerts"])


@router.post(
    "",
    response_model=AlertResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_auth_write)],
)
async def create_alert(
    payload: AlertCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> AlertResponse:
    return await AlertService(db).create_alert(user_id=current.user.id, payload=payload)


@router.get("/nearby", response_model=list[AlertResponse])
async def nearby_alerts(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    radius_km: float = Query(default=5.0, gt=0.1, le=100.0),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[AlertResponse]:
    return await AlertService(db).nearby_alerts(
        lat=lat,
        lng=lng,
        radius_km=radius_km,
        limit=limit,
        offset=offset,
    )


@router.get("/{alert_id}", response_model=AlertResponse)
async def get_alert(
    alert_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> AlertResponse:
    return await AlertService(db).get_alert(alert_id)


@router.post("/{alert_id}/vote", response_model=AlertResponse)
async def vote_alert(
    alert_id: uuid.UUID,
    payload: AlertVoteRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> AlertResponse:
    return await AlertService(db).vote_alert(
        alert_id=alert_id,
        user_id=current.user.id,
        choice=payload.choice,
    )


@router.post(
    "/{alert_id}/report",
    response_model=MessageResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_auth_write)],
)
async def report_alert(
    alert_id: uuid.UUID,
    payload: AlertReportRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await AlertService(db).report_alert(
        alert_id=alert_id,
        user_id=current.user.id,
        reason=payload.reason,
    )
    return MessageResponse(message="Alert reported for review")


@router.delete("/{alert_id}", response_model=MessageResponse)
async def delete_alert(
    alert_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await AlertService(db).delete_alert(
        alert_id=alert_id,
        user_id=current.user.id,
        roles=current.roles,
    )
    return MessageResponse(message="Alert deleted")
