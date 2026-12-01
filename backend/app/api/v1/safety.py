import uuid

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.schemas.safety import (
    CheckinCreateRequest,
    CheckinResponse,
    CloseCircleOverviewResponse,
    EvidenceMetadataCreateRequest,
    EvidenceMetadataResponse,
    InviteResponse,
    RideCreateRequest,
    RideLocationRequest,
    RideResponse,
    ScreamEventRequest,
    TrustedCircleCreateRequest,
    TrustedCircleInviteRequest,
    TrustedCircleJoinRequest,
    TrustedCircleMemberRequest,
    TrustedCircleResponse,
)
from app.services.safety_service import SafetyService

router = APIRouter(tags=["safety"])


@router.post("/trusted-circles", response_model=TrustedCircleResponse, status_code=status.HTTP_201_CREATED)
async def create_circle(
    payload: TrustedCircleCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> TrustedCircleResponse:
    return await SafetyService(db).create_circle(owner_id=current.user.id, name=payload.name)


@router.get("/trusted-circles", response_model=list[TrustedCircleResponse])
async def list_circles(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[TrustedCircleResponse]:
    return await SafetyService(db).list_circles(current.user.id)


@router.get("/trusted-circles/overview", response_model=CloseCircleOverviewResponse)
async def get_circle_overview(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> CloseCircleOverviewResponse:
    return await SafetyService(db).get_circle_overview(current.user.id)


@router.post("/trusted-circles/members", response_model=TrustedCircleResponse, status_code=status.HTTP_201_CREATED)
async def add_circle_member(
    payload: TrustedCircleMemberRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> TrustedCircleResponse:
    return await SafetyService(db).add_circle_member(
        owner_id=current.user.id,
        member_user_id=payload.user_id,
    )


@router.delete("/trusted-circles/members/{user_id}", response_model=TrustedCircleResponse)
async def remove_circle_member(
    user_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> TrustedCircleResponse:
    return await SafetyService(db).remove_circle_member(
        owner_id=current.user.id,
        member_user_id=user_id,
    )


@router.delete("/trusted-circles/{circle_id}/leave", response_model=MessageResponse)
async def leave_circle(
    circle_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await SafetyService(db).leave_circle(circle_id=circle_id, user_id=current.user.id)
    return MessageResponse(message="Left circle")


@router.post("/trusted-circles/{circle_id}/invite", response_model=InviteResponse, status_code=status.HTTP_201_CREATED)
async def create_invite(
    circle_id: uuid.UUID,
    payload: TrustedCircleInviteRequest | None = None,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> InviteResponse:
    return await SafetyService(db).create_invite(
        circle_id=circle_id,
        owner_id=current.user.id,
        expires_in_minutes=payload.expires_in_minutes if payload else 10,
    )


@router.post("/trusted-circles/join", response_model=TrustedCircleResponse)
async def join_circle(
    payload: TrustedCircleJoinRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> TrustedCircleResponse:
    return await SafetyService(db).join_circle(
        user_id=current.user.id,
        invite_token=payload.invite_token,
    )


@router.post("/checkins", response_model=CheckinResponse, status_code=status.HTTP_201_CREATED)
async def start_checkin(
    payload: CheckinCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> CheckinResponse:
    return await SafetyService(db).start_checkin(user_id=current.user.id, payload=payload)


@router.post("/checkins/{checkin_id}/complete", response_model=CheckinResponse)
async def complete_checkin(
    checkin_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> CheckinResponse:
    return await SafetyService(db).update_checkin_status(
        checkin_id=checkin_id,
        user_id=current.user.id,
        new_status="completed",
    )


@router.post("/checkins/{checkin_id}/cancel", response_model=CheckinResponse)
async def cancel_checkin(
    checkin_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> CheckinResponse:
    return await SafetyService(db).update_checkin_status(
        checkin_id=checkin_id,
        user_id=current.user.id,
        new_status="cancelled",
    )


@router.post("/checkins/{checkin_id}/duress", response_model=CheckinResponse)
async def duress_checkin(
    checkin_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> CheckinResponse:
    return await SafetyService(db).update_checkin_status(
        checkin_id=checkin_id,
        user_id=current.user.id,
        new_status="escalated",
    )


@router.post("/rides", response_model=RideResponse, status_code=status.HTTP_201_CREATED)
async def start_ride(
    payload: RideCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> RideResponse:
    return await SafetyService(db).start_ride(user_id=current.user.id, payload=payload)


@router.post("/rides/{ride_id}/locations", response_model=RideResponse)
async def update_ride_location(
    ride_id: uuid.UUID,
    payload: RideLocationRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> RideResponse:
    return await SafetyService(db).update_ride_location(
        ride_id=ride_id,
        user_id=current.user.id,
        payload=payload,
    )


@router.post("/rides/{ride_id}/complete", response_model=RideResponse)
async def complete_ride(
    ride_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> RideResponse:
    return await SafetyService(db).complete_ride(ride_id=ride_id, user_id=current.user.id)


@router.post("/evidence/metadata", response_model=EvidenceMetadataResponse, status_code=status.HTTP_201_CREATED)
async def record_evidence_metadata(
    payload: EvidenceMetadataCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> EvidenceMetadataResponse:
    return await SafetyService(db).record_evidence_metadata(
        user_id=current.user.id,
        payload=payload,
    )


@router.get("/evidence/metadata", response_model=list[EvidenceMetadataResponse])
async def list_evidence_metadata(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[EvidenceMetadataResponse]:
    return await SafetyService(db).list_evidence_metadata(current.user.id)


@router.post("/safety/scream-event", response_model=MessageResponse, status_code=status.HTTP_201_CREATED)
async def record_scream_event(
    payload: ScreamEventRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await SafetyService(db).record_scream_event(user_id=current.user.id, payload=payload)
    return MessageResponse(message="Scream event recorded")
