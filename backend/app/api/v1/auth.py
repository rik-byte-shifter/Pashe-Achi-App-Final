import uuid

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.core.permissions import AuthenticatedUser, require_authenticated
from app.core.rate_limit import rate_limit_auth_write, rate_limit_login
from app.db.models import UserSession
from app.db.session import get_db
from app.integrations.email import EmailProvider, get_email_provider
from app.schemas.auth import (
    AuthTokenResponse,
    ChangePasswordRequest,
    ForgotPasswordRequest,
    GoogleAuthRequest,
    LoginRequest,
    MessageResponse,
    RefreshRequest,
    RegisterRequest,
    ResendVerificationRequest,
    ResetPasswordRequest,
    SessionInfoResponse,
    UserProfileResponse,
    VerifyEmailRequest,
)
from app.services.auth_service import AuthService

router = APIRouter(prefix="/auth", tags=["auth"])


def _maybe_set_auth_cookies(
    request: Request,
    response: Response,
    tokens: AuthTokenResponse,
) -> None:
    if request.headers.get("X-Client-Type", "").lower() != "browser":
        return
    settings = get_settings()
    response.set_cookie(
        key="pashe_access_token",
        value=tokens.access_token,
        httponly=True,
        secure=settings.cookie_secure,
        samesite="lax",
        max_age=tokens.expires_in,
    )
    response.set_cookie(
        key="pashe_refresh_token",
        value=tokens.refresh_token,
        httponly=True,
        secure=settings.cookie_secure,
        samesite="strict",
        path="/api/v1/auth",
        max_age=settings.refresh_token_expire_days * 86400,
    )


def _clear_auth_cookies(response: Response) -> None:
    response.delete_cookie("pashe_access_token")
    response.delete_cookie("pashe_refresh_token", path="/api/v1/auth")


@router.post(
    "/register",
    response_model=AuthTokenResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_auth_write)],
)
async def register(
    payload: RegisterRequest,
    request: Request,
    response: Response,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> AuthTokenResponse:
    tokens = await AuthService(db, email_provider).register(payload)
    _maybe_set_auth_cookies(request, response, tokens)
    return tokens


@router.post(
    "/login",
    response_model=AuthTokenResponse,
    dependencies=[Depends(rate_limit_login)],
)
async def login(
    payload: LoginRequest,
    request: Request,
    response: Response,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> AuthTokenResponse:
    tokens = await AuthService(db, email_provider).login(payload)
    _maybe_set_auth_cookies(request, response, tokens)
    return tokens


@router.post(
    "/google",
    response_model=AuthTokenResponse,
    dependencies=[Depends(rate_limit_login)],
)
async def google_login(
    payload: GoogleAuthRequest,
    request: Request,
    response: Response,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> AuthTokenResponse:
    tokens = await AuthService(db, email_provider).google_login(payload)
    _maybe_set_auth_cookies(request, response, tokens)
    return tokens


@router.post("/refresh", response_model=AuthTokenResponse)
async def refresh(
    request: Request,
    response: Response,
    payload: RefreshRequest | None = None,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> AuthTokenResponse:
    token = (payload.refresh_token if payload else None) or request.cookies.get("pashe_refresh_token")
    if not token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token required")
    tokens = await AuthService(db, email_provider).refresh(token)
    _maybe_set_auth_cookies(request, response, tokens)
    return tokens


@router.post("/logout", response_model=MessageResponse)
async def logout(
    response: Response,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).logout(
        user_id=current.user.id,
        session_id=current.session_id,
    )
    _clear_auth_cookies(response)
    return MessageResponse(message="Logged out of current session")


@router.post("/logout-all", response_model=MessageResponse)
async def logout_all(
    response: Response,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    count = await AuthService(db, email_provider).logout_all(user_id=current.user.id)
    _clear_auth_cookies(response)
    return MessageResponse(message=f"Revoked {count} active session(s)")


@router.get("/sessions", response_model=list[SessionInfoResponse])
async def list_sessions(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[SessionInfoResponse]:
    rows = await db.scalars(
        select(UserSession)
        .where(UserSession.user_id == current.user.id)
        .order_by(UserSession.created_at.desc())
    )
    return [
        SessionInfoResponse(
            id=row.id,
            device_id=row.device_id,
            expires_at=row.expires_at,
            revoked_at=row.revoked_at,
            created_at=row.created_at,
        )
        for row in rows.all()
    ]


@router.delete("/sessions/{session_id}", response_model=MessageResponse)
async def revoke_session(
    session_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).revoke_session(
        user_id=current.user.id,
        target_session_id=session_id,
    )
    return MessageResponse(message="Session revoked")


@router.get("/me", response_model=UserProfileResponse)
async def me(current: AuthenticatedUser = Depends(require_authenticated)) -> UserProfileResponse:
    return UserProfileResponse(
        id=current.user.id,
        email=current.user.email,
        display_name=current.user.display_name,
        preferred_language=current.user.preferred_language,
        email_verified=current.user.email_verified,
        roles=current.roles,
        created_at=current.user.created_at,
    )


@router.post("/change-password", response_model=MessageResponse)
async def change_password(
    payload: ChangePasswordRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).change_password(
        user_id=current.user.id,
        current_password=payload.current_password,
        new_password=payload.new_password,
    )
    return MessageResponse(message="Password updated. Please sign in again.")


@router.post(
    "/forgot-password",
    response_model=MessageResponse,
    dependencies=[Depends(rate_limit_auth_write)],
)
async def forgot_password(
    payload: ForgotPasswordRequest,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).request_password_reset(payload.email)
    return MessageResponse(
        message="If an account with that email exists, password reset instructions have been sent."
    )


@router.post(
    "/reset-password",
    response_model=MessageResponse,
    dependencies=[Depends(rate_limit_login)],
)
async def reset_password(
    payload: ResetPasswordRequest,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).reset_password(
        token=payload.token,
        new_password=payload.new_password,
    )
    return MessageResponse(message="Password has been reset successfully")


@router.post(
    "/verify-email",
    response_model=MessageResponse,
    dependencies=[Depends(rate_limit_login)],
)
async def verify_email(
    payload: VerifyEmailRequest,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).verify_email(payload.token)
    return MessageResponse(message="Email verified successfully")


@router.post(
    "/resend-verification",
    response_model=MessageResponse,
    dependencies=[Depends(rate_limit_auth_write)],
)
async def resend_verification(
    payload: ResendVerificationRequest,
    db: AsyncSession = Depends(get_db),
    email_provider: EmailProvider = Depends(get_email_provider),
) -> MessageResponse:
    await AuthService(db, email_provider).resend_verification(payload.email)
    return MessageResponse(
        message="If an unverified account with that email exists, a verification email has been sent."
    )
