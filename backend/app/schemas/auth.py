import uuid
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, EmailStr, Field, field_validator


def _validate_password_strength(v: str) -> str:
    if len(v) < 8:
        raise ValueError("Password must be at least 8 characters long")
    if not any(c.islower() for c in v) or not any(c.isupper() for c in v) or not any(c.isdigit() for c in v):
        raise ValueError("Password must include lowercase, uppercase, and a digit")
    return v


class DeviceInfo(BaseModel):
    device_fingerprint: str = Field(min_length=4, max_length=128)
    platform: Literal["android", "ios", "web"] = "android"
    app_version: Optional[str] = Field(default=None, max_length=32)


class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    display_name: str = Field(min_length=1, max_length=100)
    preferred_language: Literal["en", "bn"] = "en"
    device: Optional[DeviceInfo] = None

    @field_validator("password")
    @classmethod
    def check_password(cls, v: str) -> str:
        return _validate_password_strength(v)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)
    device: Optional[DeviceInfo] = None


class GoogleAuthRequest(BaseModel):
    id_token: str = Field(min_length=20)
    device: Optional[DeviceInfo] = None


class RefreshRequest(BaseModel):
    refresh_token: Optional[str] = Field(default=None, min_length=16)


class LogoutRequest(BaseModel):
    refresh_token: Optional[str] = Field(default=None, min_length=16)


class ChangePasswordRequest(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def check_new_password(cls, v: str) -> str:
        return _validate_password_strength(v)


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    token: str = Field(min_length=16)
    new_password: str = Field(min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def check_reset_password(cls, v: str) -> str:
        return _validate_password_strength(v)


class VerifyEmailRequest(BaseModel):
    token: str = Field(min_length=16)


class ResendVerificationRequest(BaseModel):
    email: EmailStr


class UserProfileResponse(BaseModel):
    id: uuid.UUID
    email: Optional[str]
    display_name: str
    preferred_language: str
    email_verified: bool
    roles: list[str]
    created_at: datetime


class AuthTokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
    session_id: uuid.UUID
    user: UserProfileResponse


class SessionInfoResponse(BaseModel):
    id: uuid.UUID
    device_id: Optional[uuid.UUID]
    expires_at: datetime
    revoked_at: Optional[datetime]
    created_at: datetime


class MessageResponse(BaseModel):
    message: str
