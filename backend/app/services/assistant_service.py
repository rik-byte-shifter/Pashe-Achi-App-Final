import uuid
from typing import Any

from fastapi import HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.core.rate_limit import InMemoryRateLimiter
from app.integrations.ai_providers import AiProviderRouter
from app.schemas.hazards_ai import AssistantChatRequest, AssistantChatResponse, SaferRouteRequest
from app.services.hazard_service import HazardService

OFFLINE_KB_EN = (
    "Bangladesh emergency helplines: 999 (National Emergency: Police, Fire, Ambulance), "
    "109 (Women & Children Violence Prevention), 102 (Fire Service), 1098 (Child Helpline). "
    "If you are in immediate danger, press SOS in the app or call 999 now."
)

OFFLINE_KB_BN = (
    "বাংলাদেশ জরুরি হেল্পলাইন: ৯৯৯ (পুলিশ, ফায়ার সার্ভিস, অ্যাম্বুলেন্স), "
    "১০৯ (নারী ও শিশু নির্যাতন প্রতিরোধ), ১০২ (ফায়ার সার্ভিস), ১০৯৮ (শিশু হেল্পলাইন)। "
    "তাৎক্ষণিক বিপদে থাকলে অ্যাপে SOS চাপুন বা এখনই ৯৯৯-এ কল করুন।"
)

CRISIS_KEYWORDS = ("help", "danger", "sos", "fire", "bleeding", "attack", "stalking", "বিপদ", "বাঁচাও", "আগুন")


class _NearestPlacesArgs(BaseModel):
    lat: float = Field(ge=-90.0, le=90.0)
    lng: float = Field(ge=-180.0, le=180.0)
    kind: str | None = Field(default=None, pattern="^(police|hospital|fire_station|pharmacy|shelter|school)$")


class _RadiusArgs(BaseModel):
    lat: float = Field(ge=-90.0, le=90.0)
    lng: float = Field(ge=-180.0, le=180.0)
    radius_km: float = Field(default=3.0, gt=0.1, le=50.0)


class AssistantService:
    """Backend AI assistant with provider fallback, rate limiting, PII redaction, and validated tools."""

    _user_limiter = InMemoryRateLimiter(max_requests=30, window_seconds=86400)

    def __init__(self, db: AsyncSession, router: AiProviderRouter | None = None) -> None:
        self.db = db
        self.router = router or AiProviderRouter()
        self.settings = get_settings()

    def _check_quota(self, user_id: uuid.UUID) -> None:
        self._user_limiter.max_requests = self.settings.ai_daily_user_limit
        self._user_limiter.check(f"ai:{user_id}")

    async def chat(self, *, user_id: uuid.UUID, payload: AssistantChatRequest) -> AssistantChatResponse:
        self._check_quota(user_id)
        lowered = payload.message.lower()
        crisis = any(k in lowered for k in CRISIS_KEYWORDS)

        kb = OFFLINE_KB_BN if payload.language == "bn" else OFFLINE_KB_EN
        lang_rule = "Reply ONLY in Bangla." if payload.language == "bn" else "Reply ONLY in clear English."
        system_prompt = (
            "You are Pashe Achi Assistant for Bangladesh urban safety and disasters. "
            f"{lang_rule} Keep answers concise (<=6 lines). "
            "For immediate danger tell the user to press SOS or call 999. "
            f"Verified numbers: {kb}"
        )

        completion = await self.router.generate(
            system_prompt=system_prompt,
            user_prompt=payload.message,
        )
        if completion is not None:
            return AssistantChatResponse(
                reply=completion.text,
                provider=completion.provider,
                crisis=crisis,
                sources=["verified_bd_helplines"],
            )

        return AssistantChatResponse(
            reply=kb,
            provider="offline_kb",
            crisis=crisis,
            sources=["999.gov.bd", "mowca.gov.bd (109)", "police.gov.bd (1098)"],
        )

    async def run_tool(
        self,
        *,
        user_id: uuid.UUID,
        tool_name: str,
        arguments: dict[str, Any],
    ) -> dict[str, Any]:
        self._check_quota(user_id)
        hazards = HazardService(self.db)

        try:
            if tool_name == "nearest_safe_places":
                args = _NearestPlacesArgs.model_validate(arguments)
                places = await hazards.nearest_facilities(lat=args.lat, lng=args.lng, kind=args.kind)
                return {"tool": tool_name, "places": [p.model_dump() for p in places]}

            if tool_name == "area_risk":
                args = _RadiusArgs.model_validate(arguments)
                return {"tool": tool_name, **(await hazards.area_risk(lat=args.lat, lng=args.lng, radius_km=args.radius_km))}

            if tool_name == "hazards_now":
                args = _RadiusArgs.model_validate(arguments)
                snap = await hazards.current_hazards(lat=args.lat, lng=args.lng)
                return {"tool": tool_name, "snapshot": snap.model_dump(mode="json")}

            if tool_name == "resilience_score":
                divs = await hazards.division_resilience()
                return {"tool": tool_name, "divisions": [d.model_dump() for d in divs]}

            if tool_name == "waterlogging_near":
                args = _RadiusArgs.model_validate(arguments)
                items = await hazards.nearby_waterlogging(lat=args.lat, lng=args.lng, radius_km=args.radius_km)
                return {"tool": tool_name, "reports": items}

            if tool_name == "plan_route":
                req = SaferRouteRequest.model_validate(arguments)
                route = await hazards.plan_safer_route(req)
                return {"tool": tool_name, "route": route.model_dump()}
        except HTTPException:
            raise
        except Exception as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Invalid tool arguments: {exc}",
            ) from exc

        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Unauthorized tool")
