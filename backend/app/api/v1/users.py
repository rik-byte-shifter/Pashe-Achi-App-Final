import uuid
from datetime import datetime, timezone
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.db.models import User, UserPreference, UserSession
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.services.geo_service import haversine_km, validate_wgs84

router = APIRouter(prefix="/users", tags=["users"])


class UserProfilePatchRequest(BaseModel):
    display_name: str | None = Field(default=None, min_length=1, max_length=100)
    phone_number: str | None = Field(default=None, max_length=30)
    photo_url: str | None = Field(default=None, max_length=1024)
    preferred_language: str | None = Field(default=None, pattern="^(en|bn)$")
    age_range: str | None = Field(default=None, max_length=32)
    gender: str | None = Field(default=None, max_length=32)
    blood_group: str | None = Field(default=None, max_length=16)
    city_area: str | None = Field(default=None, max_length=100)
    occupation_type: str | None = Field(default=None, max_length=64)
    workplace_institution_name: str | None = Field(default=None, max_length=120)
    emergency_note: str | None = Field(default=None, max_length=500)
    alternative_phone_number: str | None = Field(default=None, max_length=30)
    preferences: dict[str, Any] | None = None


class PresenceUpdateRequest(BaseModel):
    latitude: float | None = Field(default=None, ge=-90.0, le=90.0)
    longitude: float | None = Field(default=None, ge=-180.0, le=180.0)
    is_online: bool = True


def _serialize_me(user: User, pref: UserPreference | None, roles: list[str]) -> dict[str, Any]:
    extra = dict((pref.notification_preferences if pref else None) or {})
    profile_meta = dict(extra.get("_profile", {}))
    user_prefs = {k: v for k, v in extra.items() if not k.startswith("_")}
    return {
        "id": str(user.id),
        "email": user.email,
        "display_name": user.display_name,
        "phone_number": user.phone,
        "photo_url": user.profile_image,
        "preferred_language": user.preferred_language,
        "email_verified": user.email_verified,
        "roles": roles,
        "preferences": user_prefs,
        **profile_meta,
    }


@router.get("/me")
async def get_my_profile(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    pref = await db.get(UserPreference, current.user.id)
    return _serialize_me(current.user, pref, current.roles)


@router.patch("/me")
async def update_my_profile(
    payload: UserProfilePatchRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    user = current.user
    if payload.display_name is not None:
        user.display_name = payload.display_name.strip()
    if payload.phone_number is not None:
        user.phone = payload.phone_number.strip() or None
    if payload.photo_url is not None:
        user.profile_image = payload.photo_url.strip() or None
    if payload.preferred_language is not None:
        user.preferred_language = payload.preferred_language

    pref = await db.get(UserPreference, user.id)
    if pref is None:
        pref = UserPreference(user_id=user.id, locale=user.preferred_language, notification_preferences={})
        db.add(pref)
    merged = dict(pref.notification_preferences or {})
    profile_meta = dict(merged.get("_profile", {}))
    for field in (
        "age_range",
        "gender",
        "blood_group",
        "city_area",
        "occupation_type",
        "workplace_institution_name",
        "emergency_note",
        "alternative_phone_number",
    ):
        val = getattr(payload, field)
        if val is not None:
            profile_meta[field] = val.strip()
    merged["_profile"] = profile_meta
    if payload.preferences is not None:
        for k, v in payload.preferences.items():
            if not str(k).startswith("_"):
                merged[str(k)] = v
    pref.notification_preferences = merged
    if payload.preferred_language is not None:
        pref.locale = payload.preferred_language

    await db.commit()
    await db.refresh(user)
    await db.refresh(pref)
    return _serialize_me(user, pref, current.roles)


@router.delete("/me", response_model=MessageResponse)
async def delete_my_account(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    now = datetime.now(timezone.utc)
    current.user.account_status = "deleted"
    sessions = (
        await db.scalars(
            select(UserSession).where(
                UserSession.user_id == current.user.id,
                UserSession.revoked_at.is_(None),
            )
        )
    ).all()
    for sess in sessions:
        sess.revoked_at = now
    await db.commit()
    return MessageResponse(message="Account deleted")


@router.post("/me/presence", response_model=MessageResponse)
async def update_my_presence(
    payload: PresenceUpdateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    pref = await db.get(UserPreference, current.user.id)
    if pref is None:
        pref = UserPreference(user_id=current.user.id, locale=current.user.preferred_language, notification_preferences={})
        db.add(pref)
    merged = dict(pref.notification_preferences or {})
    presence = dict(merged.get("_presence", {}))
    presence["is_online"] = payload.is_online
    presence["updated_at"] = datetime.now(timezone.utc).isoformat()
    if payload.latitude is not None and payload.longitude is not None:
        presence["latitude"] = round(payload.latitude, 3)
        presence["longitude"] = round(payload.longitude, 3)
    merged["_presence"] = presence
    pref.notification_preferences = merged
    await db.commit()
    return MessageResponse(message="Presence updated")


@router.get("/nearby")
async def nearby_users(
    lat: float = Query(ge=-90.0, le=90.0),
    lng: float = Query(ge=-180.0, le=180.0),
    radius_km: float = Query(default=5.0, gt=0.1, le=50.0),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict[str, Any]]:
    validate_wgs84(lat, lng)
    rows = (
        await db.execute(
            select(User, UserPreference)
            .join(UserPreference, UserPreference.user_id == User.id)
            .where(User.account_status == "active", User.id != current.user.id)
        )
    ).all()
    results: list[dict[str, Any]] = []
    for u, p in rows:
        presence = (p.notification_preferences or {}).get("_presence") or {}
        if not presence.get("is_online"):
            continue
        ulat = presence.get("latitude")
        ulng = presence.get("longitude")
        if not isinstance(ulat, (int, float)) or not isinstance(ulng, (int, float)):
            continue
        if haversine_km(lat, lng, float(ulat), float(ulng)) <= radius_km:
            results.append(
                {
                    "id": str(u.id),
                    "display_name": u.display_name,
                    "is_online": True,
                    "latitude": float(ulat),
                    "longitude": float(ulng),
                }
            )
    return results


@router.get("/contacts")
async def list_chat_directory(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict[str, Any]]:
    users = (
        await db.scalars(
            select(User)
            .where(User.account_status == "active", User.id != current.user.id)
            .limit(100)
        )
    ).all()
    return [
        {
            "id": str(u.id),
            "display_name": u.display_name,
            "photo_url": u.profile_image,
        }
        for u in users
    ]


@router.get("/{user_id}/public-profile")
@router.get("/{user_id}")
async def get_public_profile(
    user_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    user = await db.get(User, user_id)
    if user is None or user.account_status != "active":
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    return {
        "id": str(user.id),
        "display_name": user.display_name,
        "photo_url": user.profile_image,
        "preferred_language": user.preferred_language,
    }
