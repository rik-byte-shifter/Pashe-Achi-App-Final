import base64
import hashlib
import re
import secrets
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError, VerificationError, InvalidHashError
from cryptography.fernet import Fernet, InvalidToken
from jwt import PyJWKClient

from app.config import get_settings

_password_hasher = PasswordHasher(
    time_cost=3,
    memory_cost=65536,
    parallelism=4,
    hash_len=32,
    salt_len=16,
)

GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs"
GOOGLE_ISSUERS = ("https://accounts.google.com", "accounts.google.com")
_google_jwks_client = PyJWKClient(GOOGLE_JWKS_URL)


def _get_fernet() -> Fernet:
    """Derive a valid 32-byte Fernet key from FIELD_ENCRYPTION_KEY or JWT_SECRET_KEY in dev."""
    settings = get_settings()
    raw = settings.field_encryption_key.strip()
    if raw:
        try:
            return Fernet(raw.encode("utf-8"))
        except Exception:
            digest = hashlib.sha256(raw.encode("utf-8")).digest()
            return Fernet(base64.urlsafe_b64encode(digest))
    digest = hashlib.sha256(settings.jwt_secret_key.encode("utf-8")).digest()
    return Fernet(base64.urlsafe_b64encode(digest))


def encrypt_sensitive(plaintext: str) -> str:
    """Encrypt sensitive application-layer fields (e.g., UnifiedPush endpoints, phone numbers)."""
    if not plaintext:
        return ""
    return _get_fernet().encrypt(plaintext.encode("utf-8")).decode("utf-8")


def decrypt_sensitive(ciphertext: str) -> str:
    """Decrypt sensitive application-layer fields."""
    if not ciphertext:
        return ""
    try:
        return _get_fernet().decrypt(ciphertext.encode("utf-8")).decode("utf-8")
    except InvalidToken as exc:
        raise ValueError("Unable to decrypt sensitive field with configured key") from exc


def hash_password(password: str) -> str:
    """Hash a password using Argon2id."""
    return _password_hasher.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    """Verify a plaintext password against an Argon2id hash."""
    try:
        return _password_hasher.verify(password_hash, password)
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def generate_opaque_token(nbytes: int = 48) -> str:
    """Generate a high-entropy URL-safe opaque token."""
    return secrets.token_urlsafe(nbytes)


_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def generate_human_code(length: int = 8) -> str:
    """Short code a person can type from an email (no 0/O/1/I ambiguity)."""
    return "".join(secrets.choice(_CODE_ALPHABET) for _ in range(length))


def hash_token(token: str) -> str:
    """Hash an opaque token with SHA-256 before database storage."""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def normalize_phone_hash(phone: str | None) -> str | None:
    """Normalize a phone number to digits and return its SHA-256 hex digest."""
    if not phone:
        return None
    digits = re.sub(r"\D", "", phone)
    if not digits:
        return None
    return hashlib.sha256(digits.encode("utf-8")).hexdigest()


def create_access_token(
    *,
    user_id: uuid.UUID,
    session_id: uuid.UUID,
    roles: list[str],
    expires_delta: timedelta | None = None,
) -> tuple[str, int]:
    """Create a signed HS256 JWT access token and return (token, expires_in_seconds)."""
    settings = get_settings()
    now = datetime.now(timezone.utc)
    delta = expires_delta or timedelta(minutes=settings.access_token_expire_minutes)
    exp = now + delta
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "sid": str(session_id),
        "roles": roles,
        "iss": settings.jwt_issuer,
        "aud": settings.jwt_audience,
        "iat": int(now.timestamp()),
        "exp": int(exp.timestamp()),
        "jti": str(uuid.uuid4()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm="HS256")
    return token, int(delta.total_seconds())


def decode_access_token(token: str) -> dict[str, Any]:
    """Verify and decode a JWT access token."""
    settings = get_settings()
    return jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=["HS256"],
        audience=settings.jwt_audience,
        issuer=settings.jwt_issuer,
        options={"require": ["sub", "sid", "exp", "iat", "iss", "aud"]},
    )


def verify_google_id_token(id_token: str) -> dict[str, Any]:
    """Verify Google ID token signature, audience, issuer, and expiry via Google JWKS."""
    settings = get_settings()
    if not settings.google_client_id:
        raise ValueError("GOOGLE_CLIENT_ID is not configured on the server")
    signing_key = _google_jwks_client.get_signing_key_from_jwt(id_token)
    claims = jwt.decode(
        id_token,
        signing_key.key,
        algorithms=["RS256"],
        audience=settings.google_client_id,
        options={"require": ["sub", "email", "exp", "iat", "iss", "aud"]},
    )
    if claims.get("iss") not in GOOGLE_ISSUERS:
        raise jwt.InvalidIssuerError("Invalid Google token issuer")
    if claims.get("email_verified") is not True:
        raise ValueError("Google account email is not verified")
    return claims


async def verify_google_access_token(access_token: str) -> dict[str, Any]:
    """Verify a Google OAuth2 access token (used by Google Sign-In on Web) via Google's endpoints."""
    import httpx

    settings = get_settings()
    if not settings.google_client_id:
        raise ValueError("GOOGLE_CLIENT_ID is not configured on the server")
    async with httpx.AsyncClient(timeout=10) as client:
        info_resp = await client.get(
            "https://www.googleapis.com/oauth2/v3/tokeninfo",
            params={"access_token": access_token},
        )
        if info_resp.status_code != 200:
            raise ValueError("Invalid Google access token")
        info = info_resp.json()
        aud = info.get("aud") or info.get("azp")
        if aud != settings.google_client_id:
            raise ValueError("Google access token audience mismatch")
        user_resp = await client.get(
            "https://www.googleapis.com/oauth2/v3/userinfo",
            headers={"Authorization": f"Bearer {access_token}"},
        )
        if user_resp.status_code != 200:
            raise ValueError("Failed to fetch Google userinfo")
        claims = user_resp.json()
    if claims.get("email_verified") is not True:
        raise ValueError("Google account email is not verified")
    if not claims.get("sub") or not claims.get("email"):
        raise ValueError("Google userinfo missing sub or email")
    return claims
