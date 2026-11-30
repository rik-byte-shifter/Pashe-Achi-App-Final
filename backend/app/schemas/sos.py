import uuid
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field, field_validator


class SosCreateRequest(BaseModel):
    id: uuid.UUID = Field(description="Client-generated UUID for strict idempotency")
    event_type: Literal["manual", "stealth", "fall", "crash", "duress", "checkin_overdue"] = "manual"
    latitude: Optional[float] = Field(default=None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(default=None, ge=-180.0, le=180.0)
    accuracy_meters: Optional[float] = Field(default=None, ge=0.0, le=50000.0)
    captured_at: Optional[datetime] = None
    is_automatic: bool = False
    is_stealth: bool = False
    description: Optional[str] = Field(default=None, max_length=500)

    @field_validator("longitude")
    @classmethod
    def check_coordinate_pair(cls, v: Optional[float], info) -> Optional[float]:
        lat = info.data.get("latitude")
        if (lat is None) != (v is None):
            raise ValueError("latitude and longitude must both be provided or both omitted")
        return v


class SosLocationUpdateRequest(BaseModel):
    latitude: float = Field(ge=-90.0, le=90.0)
    longitude: float = Field(ge=-180.0, le=180.0)
    accuracy_meters: Optional[float] = Field(default=None, ge=0.0, le=50000.0)
    captured_at: datetime


class SosShareCreateRequest(BaseModel):
    expires_in_minutes: int = Field(default=120, ge=5, le=1440)


class SosAcknowledgeRequest(BaseModel):
    note: Optional[str] = Field(default=None, max_length=250)


class SosResponse(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    event_type: str
    status: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    is_automatic: bool
    is_stealth: bool
    description: Optional[str] = None
    created_at: datetime
    acknowledged_at: Optional[datetime] = None
    resolved_at: Optional[datetime] = None


class SosLocationResponse(BaseModel):
    id: int
    sos_event_id: uuid.UUID
    latitude: float
    longitude: float
    accuracy_meters: Optional[float] = None
    captured_at: datetime
    received_at: datetime


class SosShareResponse(BaseModel):
    share_id: uuid.UUID
    sos_event_id: uuid.UUID
    share_token: str
    expires_at: datetime


class PublicSosShareResponse(BaseModel):
    sos_event_id: uuid.UUID
    status: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    location_captured_at: Optional[datetime] = None
    expires_at: datetime
