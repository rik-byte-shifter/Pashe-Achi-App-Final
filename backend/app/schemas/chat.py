import uuid
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field


class ConversationCreateRequest(BaseModel):
    peer_user_id: uuid.UUID


class ConversationResponse(BaseModel):
    id: uuid.UUID
    conversation_type: str
    member_ids: list[uuid.UUID]
    participants: list[uuid.UUID] = Field(default_factory=list)
    participant_names: dict[str, str] = Field(default_factory=dict)
    participant_photos: dict[str, str] = Field(default_factory=dict)
    last_message: Optional[str] = None
    last_message_sender_id: Optional[uuid.UUID] = None
    last_message_at: Optional[datetime] = None
    created_at: datetime


class MessageCreateRequest(BaseModel):
    message_type: Literal["text", "image"] = "text"
    ciphertext: str = Field(min_length=1, max_length=4000)


class MessageAttachmentRequest(BaseModel):
    message_id: uuid.UUID
    cloudinary_public_id: str = Field(min_length=3, max_length=255)
    media_url: str = Field(min_length=10, max_length=500)


class MessageResponse(BaseModel):
    id: uuid.UUID
    conversation_id: uuid.UUID
    sender_id: uuid.UUID
    message_type: str
    ciphertext: Optional[str] = None
    created_at: datetime


class ContactCreateRequest(BaseModel):
    contact_name: str = Field(min_length=1, max_length=100)
    phone_number: str = Field(min_length=6, max_length=30)
    relationship: Optional[str] = Field(default=None, max_length=50)
    priority: int = Field(default=1, ge=1, le=10)


class ContactUpdateRequest(BaseModel):
    contact_name: Optional[str] = Field(default=None, min_length=1, max_length=100)
    phone_number: Optional[str] = Field(default=None, min_length=6, max_length=30)
    relationship: Optional[str] = Field(default=None, max_length=50)
    priority: Optional[int] = Field(default=None, ge=1, le=10)


class ContactResponse(BaseModel):
    id: uuid.UUID
    contact_name: str
    phone_number: str
    relationship: Optional[str] = None
    priority: int
    created_at: datetime
