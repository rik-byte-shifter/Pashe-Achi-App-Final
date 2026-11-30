from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.db.session import get_db
from app.schemas.hazards_ai import (
    DivisionResilienceResponse,
    FacilityResponse,
    HazardSnapshotResponse,
    SaferRouteRequest,
    SaferRouteResponse,
)
from app.services.hazard_service import HazardService

router = APIRouter(tags=["hazards"])


@router.get("/hazards/current", response_model=HazardSnapshotResponse)
async def current_hazards(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    crs: str = Query(default="EPSG:4326"),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> HazardSnapshotResponse:
    return await HazardService(db).current_hazards(lat=lat, lng=lng, crs=crs)


@router.get("/hazards/waterlogging", response_model=list[dict])
async def nearby_waterlogging(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    radius_km: float = Query(default=2.0, gt=0.1, le=50.0),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    return await HazardService(db).nearby_waterlogging(lat=lat, lng=lng, radius_km=radius_km)


@router.get("/hazards/risk-cells", response_model=list[dict])
async def nearby_risk_cells(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    radius_km: float = Query(default=8.0, gt=0.1, le=50.0),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    return await HazardService(db).nearby_risk_cells(lat=lat, lng=lng, radius_km=radius_km)


@router.get("/resilience/divisions", response_model=list[DivisionResilienceResponse])
async def division_resilience(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[DivisionResilienceResponse]:
    return await HazardService(db).division_resilience()


@router.get("/flood/nearby", response_model=list[dict])
async def nearby_flood(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    radius_km: float = Query(default=5.0, gt=0.1, le=50.0),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    return await HazardService(db).nearby_flood_cells(lat=lat, lng=lng, radius_km=radius_km)


@router.get("/facilities/nearby", response_model=list[FacilityResponse])
async def nearby_facilities(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    kind: str | None = Query(default=None),
    limit: int = Query(default=5, ge=1, le=20),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[FacilityResponse]:
    return await HazardService(db).nearest_facilities(lat=lat, lng=lng, kind=kind, limit=limit)


@router.post("/routes/safer", response_model=SaferRouteResponse)
async def plan_safer_route(
    payload: SaferRouteRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> SaferRouteResponse:
    return await HazardService(db).plan_safer_route(payload)
