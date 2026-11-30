import uuid
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field, model_validator

ALLOWED_ALERT_TYPES = (
    "Robbery",
    "Assault",
    "Suspicious Activity",
    "Harassment",
    "Stalking / Being followed",
    "Traffic Accident",
    "Fire",
    "Natural Disaster",
    "Waterlogging",
    "Open Manhole",
    "Fallen Tree or Pole",
    "Live Wire",
    "Road Blocked",
    "Other",
    "Emergency SOS",
)


class AlertCreateRequest(BaseModel):
    alert_type: str = Field(min_length=2, max_length=60)
    title: str = Field(min_length=1, max_length=120)
    description: str = Field(min_length=1, max_length=1000)
    latitude: float = Field(ge=-90.0, le=90.0)
    longitude: float = Field(ge=-180.0, le=180.0)
    location_name: Optional[str] = Field(default=None, max_length=200)
    severity: int = Field(default=3, ge=1, le=5)
    water_depth_level: Optional[int] = Field(default=None, ge=0, le=4)
    is_anonymous: bool = False

    @model_validator(mode="after")
    def validate_type_and_depth(self) -> "AlertCreateRequest":
        if self.alert_type not in ALLOWED_ALERT_TYPES:
            raise ValueError(f"Unsupported alert_type: {self.alert_type}")
        if self.water_depth_level is not None and self.alert_type != "Waterlogging":
            raise ValueError("water_depth_level is only valid for Waterlogging alerts")
        return self


class AlertVoteRequest(BaseModel):
    choice: Literal["confirm", "deny", "resolved"]


class AlertReportRequest(BaseModel):
    reason: str = Field(min_length=3, max_length=255)


class ModerationDecisionRequest(BaseModel):
    reason: Optional[str] = Field(default=None, max_length=500)


class AlertResponse(BaseModel):
    id: uuid.UUID
    reporter_id: Optional[uuid.UUID] = None
    alert_type: str
    title: str
    description: str
    latitude: float
    longitude: float
    location_name: Optional[str] = None
    severity: int
    water_depth_level: Optional[int] = None
    status: str
    is_anonymous: bool
    confirm_count: int = 0
    deny_count: int = 0
    created_at: datetime
