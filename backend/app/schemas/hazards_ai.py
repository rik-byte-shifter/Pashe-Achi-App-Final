from datetime import datetime
from typing import Any, Literal, Optional
import uuid

from pydantic import BaseModel, Field


class HazardComponentOut(BaseModel):
    id: str
    label: str
    score: int
    band: str
    source: str
    detail: str


class HazardSnapshotResponse(BaseModel):
    latitude: float
    longitude: float
    crs: str = "EPSG:4326"
    resilience_score: float
    resilience_band: str
    components: list[HazardComponentOut]
    fetched_at: datetime


class DivisionResilienceResponse(BaseModel):
    division: str
    latitude: float
    longitude: float
    score: float
    band: str


class FacilityResponse(BaseModel):
    id: str
    name: str
    kind: str
    latitude: float
    longitude: float
    distance_km: float


class SaferRouteRequest(BaseModel):
    from_lat: float = Field(ge=-90.0, le=90.0)
    from_lng: float = Field(ge=-180.0, le=180.0)
    to_lat: float = Field(ge=-90.0, le=90.0)
    to_lng: float = Field(ge=-180.0, le=180.0)
    crs: str = Field(default="EPSG:4326")


class SaferRouteResponse(BaseModel):
    points: list[list[float]]
    distance_m: float
    duration_s: float
    hazards_crossed: int
    source: str


class AssistantChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=1500)
    language: Literal["en", "bn"] = "en"
    latitude: Optional[float] = Field(default=None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(default=None, ge=-180.0, le=180.0)


class AssistantChatResponse(BaseModel):
    reply: str
    provider: str
    crisis: bool
    sources: list[str]


class AssistantToolRequest(BaseModel):
    tool_name: Literal[
        "nearest_safe_places",
        "area_risk",
        "hazards_now",
        "resilience_score",
        "waterlogging_near",
        "plan_route",
    ]
    arguments: dict[str, Any] = Field(default_factory=dict)


class ModelEvaluationCreateRequest(BaseModel):
    model_name: str = Field(min_length=2, max_length=80)
    model_version: str = Field(min_length=1, max_length=40)
    dataset: str = Field(min_length=2, max_length=120)
    metric_name: str = Field(min_length=1, max_length=50)
    metric_value: float


class ModelEvaluationResponse(BaseModel):
    id: uuid.UUID
    model_name: str
    model_version: str
    dataset: str
    metric_name: str
    metric_value: float
    evaluated_at: datetime
