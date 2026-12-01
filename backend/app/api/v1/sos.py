import uuid
from typing import Any

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.core.rate_limit import InMemoryRateLimiter
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.schemas.sos import (
    PublicSosShareResponse,
    SosAcknowledgeRequest,
    SosCreateRequest,
    SosLocationResponse,
    SosLocationUpdateRequest,
    SosResponse,
    SosShareCreateRequest,
    SosShareResponse,
)
from app.services.sos_service import SosService

router = APIRouter(tags=["sos"])
_public_share_limiter = InMemoryRateLimiter(max_requests=60, window_seconds=60)


@router.post("/sos", response_model=SosResponse, status_code=status.HTTP_201_CREATED)
async def create_sos(
    payload: SosCreateRequest,
    response: Response,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SosResponse:
    sos_resp, created = await SosService(db).create_sos(
        user_id=current.user.id,
        payload=payload,
    )
    if not created:
        response.status_code = status.HTTP_200_OK
    return sos_resp


@router.get("/sos", response_model=list[SosResponse])
async def list_sos(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[SosResponse]:
    return await SosService(db).list_my_sos(current.user.id)


@router.get("/sos/circle/feed")
async def list_circle_sos_feed(
    active_only: bool = Query(default=True),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict[str, Any]]:
    return await SosService(db).list_circle_sos(
        user_id=current.user.id,
        active_only=active_only,
    )


@router.get("/sos/{sos_id}/detail")
async def get_sos_detail(
    sos_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    return await SosService(db).get_sos_detail(
        sos_id=sos_id,
        user_id=current.user.id,
        roles=current.roles,
    )


@router.get("/sos/{sos_id}", response_model=SosResponse)
async def get_sos(
    sos_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SosResponse:
    return await SosService(db).get_sos(
        sos_id=sos_id,
        user_id=current.user.id,
        roles=current.roles,
    )


@router.post("/sos/{sos_id}/locations", response_model=SosLocationResponse, status_code=status.HTTP_201_CREATED)
async def append_sos_location(
    sos_id: uuid.UUID,
    payload: SosLocationUpdateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SosLocationResponse:
    return await SosService(db).append_location(
        sos_id=sos_id,
        user_id=current.user.id,
        payload=payload,
    )


@router.get("/sos/{sos_id}/locations", response_model=list[SosLocationResponse])
async def list_sos_locations(
    sos_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[SosLocationResponse]:
    return await SosService(db).list_locations(
        sos_id=sos_id,
        user_id=current.user.id,
        roles=current.roles,
    )


@router.post("/sos/{sos_id}/acknowledge", response_model=SosResponse)
async def acknowledge_sos(
    sos_id: uuid.UUID,
    payload: SosAcknowledgeRequest | None = None,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SosResponse:
    return await SosService(db).acknowledge_sos(
        sos_id=sos_id,
        user_id=current.user.id,
        roles=current.roles,
        note=payload.note if payload else None,
    )


@router.patch("/sos/{sos_id}/resolve", response_model=SosResponse)
async def resolve_sos(
    sos_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SosResponse:
    return await SosService(db).resolve_sos(
        sos_id=sos_id,
        user_id=current.user.id,
        roles=current.roles,
    )


@router.post("/sos/{sos_id}/share", response_model=SosShareResponse, status_code=status.HTTP_201_CREATED)
async def create_sos_share(
    sos_id: uuid.UUID,
    payload: SosShareCreateRequest | None = None,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SosShareResponse:
    return await SosService(db).create_share(
        sos_id=sos_id,
        user_id=current.user.id,
        expires_in_minutes=payload.expires_in_minutes if payload else 120,
    )


@router.delete("/sos/{sos_id}/share", response_model=MessageResponse)
async def revoke_sos_share(
    sos_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await SosService(db).revoke_shares(sos_id=sos_id, user_id=current.user.id)
    return MessageResponse(message="SOS share links revoked")


@router.get("/public/sos-share/{token}", response_model=PublicSosShareResponse)
async def get_public_sos_share(
    token: str,
    db: AsyncSession = Depends(get_db),
) -> PublicSosShareResponse:
    _public_share_limiter.check(f"public_share:{token[:12]}")
    return await SosService(db).get_public_share(token)
