import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional

from fastapi import HTTPException, status
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.core.security import (
    create_access_token,
    generate_human_code,
    generate_opaque_token,
    hash_password,
    hash_token,
    verify_google_access_token,
    verify_google_id_token,
    verify_password,
)
from app.db.models import (
    AuditLog,
    AuthToken,
    Device,
    User,
    UserCredential,
    UserPreference,
    UserRole,
    UserSession,
)
from app.integrations.email import EmailProvider
from app.schemas.auth import (
    AuthTokenResponse,
    DeviceInfo,
    GoogleAuthRequest,
    LoginRequest,
    RegisterRequest,
    UserProfileResponse,
)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _as_utc(dt: datetime) -> datetime:
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=timezone.utc)


class AuthService:
    """Authentication, session rotation, RBAC, device registration, and audit logging."""

    def __init__(self, db: AsyncSession, email_provider: EmailProvider) -> None:
        self.db = db
        self.email_provider = email_provider
        self.settings = get_settings()

    async def _audit(
        self,
        *,
        actor_id: Optional[uuid.UUID],
        action: str,
        resource_id: Optional[str] = None,
        details: Optional[dict] = None,
    ) -> None:
        self.db.add(
            AuditLog(
                actor_id=actor_id,
                action=action,
                resource_type="auth",
                resource_id=resource_id,
                details=details or {},
            )
        )

    async def _upsert_device(
        self,
        user_id: uuid.UUID,
        device_info: Optional[DeviceInfo],
    ) -> Optional[uuid.UUID]:
        if device_info is None:
            return None
        existing = await self.db.scalar(
            select(Device).where(
                Device.user_id == user_id,
                Device.device_fingerprint == device_info.device_fingerprint,
            )
        )
        now = _utcnow()
        if existing is not None:
            existing.platform = device_info.platform
            existing.app_version = device_info.app_version
            existing.last_seen_at = now
            return existing.id

        device = Device(
            user_id=user_id,
            device_fingerprint=device_info.device_fingerprint,
            platform=device_info.platform,
            app_version=device_info.app_version,
            last_seen_at=now,
        )
        self.db.add(device)
        await self.db.flush()
        return device.id

    async def _user_roles(self, user_id: uuid.UUID) -> list[str]:
        rows = await self.db.scalars(select(UserRole.role).where(UserRole.user_id == user_id))
        roles = list(rows.all())
        return roles or ["user"]

    async def _issue_session(
        self,
        *,
        user: User,
        device_id: Optional[uuid.UUID],
        token_family_id: Optional[uuid.UUID] = None,
    ) -> AuthTokenResponse:
        roles = await self._user_roles(user.id)
        refresh_plain = generate_opaque_token()
        refresh_hash = hash_token(refresh_plain)
        session_id = uuid.uuid4()
        family_id = token_family_id or uuid.uuid4()
        expires_at = _utcnow() + timedelta(days=self.settings.refresh_token_expire_days)

        session_row = UserSession(
            id=session_id,
            user_id=user.id,
            device_id=device_id,
            refresh_token_hash=refresh_hash,
            token_family_id=family_id,
            expires_at=expires_at,
        )
        self.db.add(session_row)
        await self.db.flush()

        access_token, expires_in = create_access_token(
            user_id=user.id,
            session_id=session_id,
            roles=roles,
        )
        return AuthTokenResponse(
            access_token=access_token,
            refresh_token=refresh_plain,
            expires_in=expires_in,
            session_id=session_id,
            user=UserProfileResponse(
                id=user.id,
                email=user.email,
                display_name=user.display_name,
                preferred_language=user.preferred_language,
                email_verified=user.email_verified,
                roles=roles,
                created_at=user.created_at,
            ),
        )

    async def _issue_auth_token(self, *, user_id: uuid.UUID, token_type: str, ttl: timedelta) -> str:
        plain = generate_human_code()
        self.db.add(
            AuthToken(
                user_id=user_id,
                token_type=token_type,
                token_hash=hash_token(plain),
                expires_at=_utcnow() + ttl,
            )
        )
        return plain

    async def register(self, payload: RegisterRequest) -> AuthTokenResponse:
        normalized_email = payload.email.strip().lower()
        existing = await self.db.scalar(select(User).where(User.email == normalized_email))
        if existing is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="An account with this email already exists",
            )

        user = User(
            email=normalized_email,
            display_name=payload.display_name.strip(),
            preferred_language=payload.preferred_language,
            email_verified=False,
        )
        self.db.add(user)
        await self.db.flush()

        self.db.add(
            UserCredential(
                user_id=user.id,
                password_hash=hash_password(payload.password),
                password_updated_at=_utcnow(),
            )
        )
        self.db.add(UserRole(user_id=user.id, role="user"))
        self.db.add(UserPreference(user_id=user.id, locale=payload.preferred_language))

        device_id = await self._upsert_device(user.id, payload.device)
        verify_token = await self._issue_auth_token(
            user_id=user.id,
            token_type="email_verify",
            ttl=timedelta(hours=self.settings.email_verify_expire_hours),
        )
        tokens = await self._issue_session(user=user, device_id=device_id)
        await self._audit(
            actor_id=user.id,
            action="auth.register",
            resource_id=str(user.id),
            details={"method": "email"},
        )
        await self.db.commit()

        await self.email_provider.send_email(
            to_email=normalized_email,
            subject="Verify your Pashe Achi email",
            body=f"Your verification token: {verify_token}",
        )
        return tokens

    async def login(self, payload: LoginRequest) -> AuthTokenResponse:
        normalized_email = payload.email.strip().lower()
        user = await self.db.scalar(select(User).where(User.email == normalized_email))
        cred = await self.db.get(UserCredential, user.id) if user is not None else None

        if user is None or cred is None or not verify_password(payload.password, cred.password_hash):
            await self._audit(
                actor_id=user.id if user else None,
                action="auth.login_failed",
                details={"reason": "invalid_credentials"},
            )
            await self.db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password",
            )

        if user.account_status != "active":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Account is suspended or deleted",
            )

        device_id = await self._upsert_device(user.id, payload.device)
        tokens = await self._issue_session(user=user, device_id=device_id)
        await self._audit(
            actor_id=user.id,
            action="auth.login_success",
            resource_id=str(tokens.session_id),
            details={"method": "email"},
        )
        await self.db.commit()
        return tokens

    async def google_login(self, payload: GoogleAuthRequest) -> AuthTokenResponse:
        try:
            if payload.id_token:
                claims = verify_google_id_token(payload.id_token)
            else:
                claims = await verify_google_access_token(payload.access_token or "")
        except Exception as exc:
            await self._audit(
                actor_id=None,
                action="auth.google_failed",
                details={"reason": type(exc).__name__},
            )
            await self.db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid Google ID token",
            ) from exc

        google_sub = str(claims["sub"])
        email = str(claims["email"]).strip().lower()
        display_name = str(claims.get("name") or email.split("@")[0])[:100]

        user = await self.db.scalar(select(User).where(User.google_sub == google_sub))
        if user is None:
            user = await self.db.scalar(select(User).where(User.email == email))
            if user is not None:
                user.google_sub = google_sub
                user.email_verified = True
            else:
                user = User(
                    email=email,
                    google_sub=google_sub,
                    display_name=display_name,
                    profile_image=claims.get("picture"),
                    email_verified=True,
                )
                self.db.add(user)
                await self.db.flush()
                self.db.add(UserRole(user_id=user.id, role="user"))
                self.db.add(UserPreference(user_id=user.id, locale="en"))

        if user.account_status != "active":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Account is suspended or deleted",
            )

        device_id = await self._upsert_device(user.id, payload.device)
        tokens = await self._issue_session(user=user, device_id=device_id)
        await self._audit(
            actor_id=user.id,
            action="auth.login_success",
            resource_id=str(tokens.session_id),
            details={"method": "google"},
        )
        await self.db.commit()
        return tokens

    async def refresh(self, refresh_token: str) -> AuthTokenResponse:
        token_hash = hash_token(refresh_token)
        session_row = await self.db.scalar(
            select(UserSession).where(UserSession.refresh_token_hash == token_hash)
        )
        if session_row is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid refresh token",
            )

        now = _utcnow()
        # Reuse detection: if a rotated/revoked token is replayed, revoke the whole family.
        if session_row.revoked_at is not None:
            await self.db.execute(
                update(UserSession)
                .where(
                    UserSession.token_family_id == session_row.token_family_id,
                    UserSession.revoked_at.is_(None),
                )
                .values(revoked_at=now)
            )
            await self._audit(
                actor_id=session_row.user_id,
                action="auth.refresh_token_reuse_detected",
                resource_id=str(session_row.token_family_id),
            )
            await self.db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Refresh token reuse detected; session family revoked",
            )

        if _as_utc(session_row.expires_at) <= now:
            session_row.revoked_at = now
            await self.db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Refresh token expired",
            )

        user = await self.db.get(User, session_row.user_id)
        if user is None or user.account_status != "active":
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Account is inactive",
            )

        session_row.revoked_at = now
        tokens = await self._issue_session(
            user=user,
            device_id=session_row.device_id,
            token_family_id=session_row.token_family_id,
        )
        await self._audit(
            actor_id=user.id,
            action="auth.refresh",
            resource_id=str(tokens.session_id),
        )
        await self.db.commit()
        return tokens

    async def logout(self, *, user_id: uuid.UUID, session_id: uuid.UUID) -> None:
        session_row = await self.db.get(UserSession, session_id)
        if session_row is not None and session_row.user_id == user_id and session_row.revoked_at is None:
            session_row.revoked_at = _utcnow()
        await self._audit(
            actor_id=user_id,
            action="auth.logout",
            resource_id=str(session_id),
        )
        await self.db.commit()

    async def revoke_session(self, *, user_id: uuid.UUID, target_session_id: uuid.UUID) -> None:
        session_row = await self.db.get(UserSession, target_session_id)
        if session_row is None or session_row.user_id != user_id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Session not found")
        if session_row.revoked_at is None:
            session_row.revoked_at = _utcnow()
        await self._audit(
            actor_id=user_id,
            action="auth.session_revoked",
            resource_id=str(target_session_id),
        )
        await self.db.commit()

    async def logout_all(self, *, user_id: uuid.UUID) -> int:
        now = _utcnow()
        result = await self.db.execute(
            update(UserSession)
            .where(UserSession.user_id == user_id, UserSession.revoked_at.is_(None))
            .values(revoked_at=now)
        )
        await self._audit(actor_id=user_id, action="auth.logout_all")
        await self.db.commit()
        return int(result.rowcount or 0)

    async def change_password(
        self,
        *,
        user_id: uuid.UUID,
        current_password: str,
        new_password: str,
    ) -> None:
        cred = await self.db.get(UserCredential, user_id)
        if cred is None or not verify_password(current_password, cred.password_hash):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Current password is incorrect",
            )
        cred.password_hash = hash_password(new_password)
        cred.password_updated_at = _utcnow()
        await self.db.execute(
            update(UserSession)
            .where(UserSession.user_id == user_id, UserSession.revoked_at.is_(None))
            .values(revoked_at=_utcnow())
        )
        await self._audit(actor_id=user_id, action="auth.password_changed")
        await self.db.commit()

    async def request_password_reset(self, email: str) -> None:
        normalized_email = email.strip().lower()
        user = await self.db.scalar(select(User).where(User.email == normalized_email))
        if user is None or user.account_status != "active":
            return
        token = await self._issue_auth_token(
            user_id=user.id,
            token_type="password_reset",
            ttl=timedelta(minutes=self.settings.password_reset_expire_minutes),
        )
        await self._audit(actor_id=user.id, action="auth.password_reset_requested")
        await self.db.commit()
        await self.email_provider.send_email(
            to_email=normalized_email,
            subject="Reset your Pashe Achi password",
            body=(
                f"Your Pashe Achi password reset code is: {token}\n\n"
                f"Enter it in the app within {self.settings.password_reset_expire_minutes} minutes. "
                "If you did not ask for this, you can ignore this email."
            ),
        )

    async def reset_password(self, *, token: str, new_password: str) -> None:
        row = await self.db.scalar(
            select(AuthToken).where(
                AuthToken.token_hash == hash_token(token.strip().upper()),
                AuthToken.token_type == "password_reset",
            )
        )
        now = _utcnow()
        if row is None or row.used_at is not None or _as_utc(row.expires_at) <= now:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid or expired password reset token",
            )
        row.used_at = now
        cred = await self.db.get(UserCredential, row.user_id)
        if cred is None:
            self.db.add(
                UserCredential(
                    user_id=row.user_id,
                    password_hash=hash_password(new_password),
                    password_updated_at=now,
                )
            )
        else:
            cred.password_hash = hash_password(new_password)
            cred.password_updated_at = now

        await self.db.execute(
            update(UserSession)
            .where(UserSession.user_id == row.user_id, UserSession.revoked_at.is_(None))
            .values(revoked_at=now)
        )
        await self._audit(actor_id=row.user_id, action="auth.password_reset_completed")
        await self.db.commit()

    async def verify_email(self, token: str) -> None:
        row = await self.db.scalar(
            select(AuthToken).where(
                AuthToken.token_hash == hash_token(token.strip().upper()),
                AuthToken.token_type == "email_verify",
            )
        )
        now = _utcnow()
        if row is None or row.used_at is not None or _as_utc(row.expires_at) <= now:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid or expired email verification token",
            )
        row.used_at = now
        user = await self.db.get(User, row.user_id)
        if user is not None:
            user.email_verified = True
        await self._audit(actor_id=row.user_id, action="auth.email_verified")
        await self.db.commit()

    async def resend_verification(self, email: str) -> None:
        normalized_email = email.strip().lower()
        user = await self.db.scalar(select(User).where(User.email == normalized_email))
        if user is None or user.email_verified or user.account_status != "active":
            return
        token = await self._issue_auth_token(
            user_id=user.id,
            token_type="email_verify",
            ttl=timedelta(hours=self.settings.email_verify_expire_hours),
        )
        await self._audit(actor_id=user.id, action="auth.verification_resent")
        await self.db.commit()
        await self.email_provider.send_email(
            to_email=normalized_email,
            subject="Verify your Pashe Achi email",
            body=f"Your verification token: {token}",
        )
