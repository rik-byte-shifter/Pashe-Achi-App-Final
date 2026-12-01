import uuid
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field


class TrustedCircleCreateRequest(BaseModel):
    name: str = Field(default="My Circle", min_length=1, max_length=80)


class TrustedCircleInviteRequest(BaseModel):
    expires_in_minutes: int = Field(default=10, ge=1, le=60)


class TrustedCircleJoinRequest(BaseModel):
    invite_token: str = Field(min_length=6, max_length=2048)


class TrustedCircleMemberRequest(BaseModel):
    user_id: uuid.UUID


class CircleMemberInfo(BaseModel):
    user_id: uuid.UUID
    display_name: str
    email: Optional[str] = None
    phone_number: Optional[str] = None
    photo_url: Optional[str] = None
    is_online: bool = False
    last_seen_at: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None


class TrustedCircleResponse(BaseModel):
    id: uuid.UUID
    owner_id: uuid.UUID
    name: str
    member_ids: list[uuid.UUID]
    members: list[CircleMemberInfo] = Field(default_factory=list)
    created_at: datetime


class JoinedCircleInfo(BaseModel):
    circle_id: uuid.UUID
    name: str
    owner_id: uuid.UUID
    owner_name: str
    owner_photo_url: Optional[str] = None
    is_online: bool = False
    joined_at: datetime


class CloseCircleOverviewResponse(BaseModel):
    my_circle: TrustedCircleResponse
    joined_circles: list[JoinedCircleInfo]


class InviteResponse(BaseModel):
    circle_id: uuid.UUID
    invite_token: str
    invite_code: Optional[str] = None
    expires_at: datetime


class CheckinCreateRequest(BaseModel):
    due_at: datetime
    note: Optional[str] = Field(default=None, max_length=200)


class CheckinResponse(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    due_at: datetime
    status: str
    note: Optional[str] = None
    created_at: datetime
    escalated_at: Optional[datetime] = None


class RideCreateRequest(BaseModel):
    vehicle_type: str = Field(default="cng", min_length=2, max_length=30)
    vehicle_info: Optional[str] = Field(default=None, max_length=120)
    destination: Optional[str] = Field(default=None, max_length=200)
    latitude: Optional[float] = Field(default=None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(default=None, ge=-180.0, le=180.0)


class RideLocationRequest(BaseModel):
    latitude: float = Field(ge=-90.0, le=90.0)
    longitude: float = Field(ge=-180.0, le=180.0)


class RideResponse(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    vehicle_type: str
    vehicle_info: Optional[str] = None
    destination: Optional[str] = None
    status: str
    started_at: datetime
    ended_at: Optional[datetime] = None


class EvidenceMetadataCreateRequest(BaseModel):
    kind: Literal["photo", "audio", "video", "document", "screenshot"]
    encrypted_object_ref: str = Field(min_length=4, max_length=500)
    sha256_checksum: str = Field(min_length=64, max_length=64)
    chain_hash: str = Field(min_length=64, max_length=64)
    latitude: Optional[float] = Field(default=None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(default=None, ge=-180.0, le=180.0)


class EvidenceMetadataResponse(BaseModel):
    id: uuid.UUID
    kind: str
    encrypted_object_ref: str
    sha256_checksum: str
    chain_hash: str
    created_at: datetime


class ScreamEventRequest(BaseModel):
    confidence: float = Field(ge=0.0, le=1.0)
    source: Literal["tflite", "heuristic", "hybrid"] = "tflite"
    latitude: Optional[float] = Field(default=None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(default=None, ge=-180.0, le=180.0)
