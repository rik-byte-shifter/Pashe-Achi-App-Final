from datetime import timedelta
import re
import uuid

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import BigInteger, select
from sqlalchemy.dialects.postgresql import JSONB, UUID as PG_UUID
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.ext.compiler import compiles

from app.core.rate_limit import auth_write_rate_limiter, login_rate_limiter
from app.core.security import create_access_token
from app.db.base import Base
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
from app.db.session import get_db
from app.integrations.email import ConsoleEmailProvider, get_email_provider
from app.main import app


def _code_from(body: str) -> str:
    match = re.search(r"\b[A-HJ-NP-Z2-9]{8}\b", body)
    assert match, body
    return match.group(0)


@compiles(PG_UUID, "sqlite")
def _compile_uuid_sqlite(type_, compiler, **kw):
    return "CHAR(36)"


@compiles(JSONB, "sqlite")
def _compile_jsonb_sqlite(type_, compiler, **kw):
    return "TEXT"


@compiles(BigInteger, "sqlite")
def _compile_bigint_sqlite(type_, compiler, **kw):
    return "INTEGER"


AUTH_TABLES = [
    User.__table__,
    UserCredential.__table__,
    UserRole.__table__,
    Device.__table__,
    UserSession.__table__,
    UserPreference.__table__,
    AuthToken.__table__,
    AuditLog.__table__,
]


@pytest_asyncio.fixture
async def test_ctx():
    login_rate_limiter.reset()
    auth_write_rate_limiter.reset()

    engine = create_async_engine("sqlite+aiosqlite:///:memory:")
    async with engine.begin() as conn:
        await conn.run_sync(lambda sync_conn: Base.metadata.create_all(sync_conn, tables=AUTH_TABLES))

    session_maker = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)
    email_provider = ConsoleEmailProvider()

    async def _override_get_db():
        async with session_maker() as session:
            yield session

    app.dependency_overrides[get_db] = _override_get_db
    app.dependency_overrides[get_email_provider] = lambda: email_provider

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        yield client, session_maker, email_provider

    app.dependency_overrides.clear()
    await engine.dispose()


@pytest.mark.asyncio
async def test_register_verify_email_and_device_registration(test_ctx) -> None:
    client, session_maker, email_provider = test_ctx
    res = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "Raisa@Example.com",
            "password": "StrongPassword123",
            "display_name": "Raisa",
            "preferred_language": "bn",
            "device": {
                "device_fingerprint": "pixel-7-abc123",
                "platform": "android",
                "app_version": "2.0.0",
            },
        },
    )
    assert res.status_code == 201
    data = res.json()
    assert data["user"]["email"] == "raisa@example.com"
    assert data["user"]["email_verified"] is False
    assert data["user"]["roles"] == ["user"]
    assert data["access_token"]
    assert data["refresh_token"]

    # Verify Argon2id hash & device stored, never plaintext
    async with session_maker() as db:
        cred = await db.scalar(select(UserCredential))
        assert cred is not None
        assert cred.password_hash.startswith("$argon2id$")
        assert "StrongPassword123" not in cred.password_hash
        device = await db.scalar(select(Device))
        assert device is not None and device.device_fingerprint == "pixel-7-abc123"
        audit = await db.scalar(select(AuditLog).where(AuditLog.action == "auth.register"))
        assert audit is not None

    # Verify email using issued token
    assert len(email_provider.sent_messages) == 1
    token = _code_from(email_provider.sent_messages[0][2])
    verify_res = await client.post("/api/v1/auth/verify-email", json={"token": token})
    assert verify_res.status_code == 200

    me_res = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {data['access_token']}"},
    )
    assert me_res.status_code == 200
    assert me_res.json()["email_verified"] is True


@pytest.mark.asyncio
async def test_duplicate_email_rejected(test_ctx) -> None:
    client, _, _ = test_ctx
    payload = {
        "email": "dup@example.com",
        "password": "StrongPassword123",
        "display_name": "First",
    }
    assert (await client.post("/api/v1/auth/register", json=payload)).status_code == 201
    dup = await client.post("/api/v1/auth/register", json=payload)
    assert dup.status_code == 409


@pytest.mark.asyncio
async def test_invalid_passwords_rejected(test_ctx) -> None:
    client, _, _ = test_ctx
    weak = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "weak@example.com",
            "password": "short",
            "display_name": "Weak",
        },
    )
    assert weak.status_code == 422

    await client.post(
        "/api/v1/auth/register",
        json={
            "email": "login@example.com",
            "password": "StrongPassword123",
            "display_name": "LoginUser",
        },
    )
    bad_login = await client.post(
        "/api/v1/auth/login",
        json={"email": "login@example.com", "password": "WrongPassword123"},
    )
    assert bad_login.status_code == 401
    assert bad_login.json()["detail"] == "Invalid email or password"


@pytest.mark.asyncio
async def test_google_login_valid_and_invalid_tokens(test_ctx, monkeypatch) -> None:
    client, _, _ = test_ctx

    def _fake_verify_bad(token: str):
        raise ValueError("Invalid audience or signature")

    monkeypatch.setattr("app.services.auth_service.verify_google_id_token", _fake_verify_bad)
    bad = await client.post("/api/v1/auth/google", json={"id_token": "x" * 30})
    assert bad.status_code == 401

    def _fake_verify_ok(token: str):
        return {
            "sub": "google-sub-999",
            "email": "google.user@example.com",
            "name": "Google User",
            "email_verified": True,
        }

    monkeypatch.setattr("app.services.auth_service.verify_google_id_token", _fake_verify_ok)
    ok = await client.post("/api/v1/auth/google", json={"id_token": "valid-" + "y" * 30})
    assert ok.status_code == 200
    assert ok.json()["user"]["email"] == "google.user@example.com"
    assert ok.json()["user"]["email_verified"] is True


@pytest.mark.asyncio
async def test_expired_access_token_rejected(test_ctx) -> None:
    client, _, _ = test_ctx
    reg = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "exp@example.com",
            "password": "StrongPassword123",
            "display_name": "ExpUser",
        },
    )
    user_id = uuid.UUID(reg.json()["user"]["id"])
    session_id = uuid.UUID(reg.json()["session_id"])

    expired_token, _ = create_access_token(
        user_id=user_id,
        session_id=session_id,
        roles=["user"],
        expires_delta=timedelta(seconds=-10),
    )
    res = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {expired_token}"},
    )
    assert res.status_code == 401


@pytest.mark.asyncio
async def test_refresh_token_rotation_and_reuse_revokes_family(test_ctx) -> None:
    client, _, _ = test_ctx
    reg = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "rot@example.com",
            "password": "StrongPassword123",
            "display_name": "RotUser",
        },
    )
    first_refresh = reg.json()["refresh_token"]

    # Normal rotation succeeds
    rot1 = await client.post("/api/v1/auth/refresh", json={"refresh_token": first_refresh})
    assert rot1.status_code == 200
    second_refresh = rot1.json()["refresh_token"]
    assert second_refresh != first_refresh

    # Replaying first_refresh triggers reuse detection and revokes family (including second_refresh)
    reuse = await client.post("/api/v1/auth/refresh", json={"refresh_token": first_refresh})
    assert reuse.status_code == 401

    after_reuse = await client.post("/api/v1/auth/refresh", json={"refresh_token": second_refresh})
    assert after_reuse.status_code == 401


@pytest.mark.asyncio
async def test_revoked_sessions_and_logout_all(test_ctx) -> None:
    client, _, _ = test_ctx
    reg = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "sess@example.com",
            "password": "StrongPassword123",
            "display_name": "SessUser",
        },
    )
    token1 = reg.json()["access_token"]

    login2 = await client.post(
        "/api/v1/auth/login",
        json={"email": "sess@example.com", "password": "StrongPassword123"},
    )
    token2 = login2.json()["access_token"]

    # Logout session 1
    assert (
        await client.post("/api/v1/auth/logout", headers={"Authorization": f"Bearer {token1}"})
    ).status_code == 200
    assert (
        await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token1}"})
    ).status_code == 401
    # Session 2 still active
    assert (
        await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token2}"})
    ).status_code == 200

    # Logout all revokes session 2
    assert (
        await client.post("/api/v1/auth/logout-all", headers={"Authorization": f"Bearer {token2}"})
    ).status_code == 200
    assert (
        await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token2}"})
    ).status_code == 401


@pytest.mark.asyncio
async def test_unauthorized_admin_access_and_admin_rbac(test_ctx) -> None:
    client, session_maker, _ = test_ctx
    reg = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "normal@example.com",
            "password": "StrongPassword123",
            "display_name": "NormalUser",
        },
    )
    token = reg.json()["access_token"]
    user_id = uuid.UUID(reg.json()["user"]["id"])

    forbidden = await client.get(
        "/api/v1/admin/ping",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert forbidden.status_code == 403

    # Grant admin role in DB and verify access
    async with session_maker() as db:
        db.add(UserRole(user_id=user_id, role="admin"))
        await db.commit()

    allowed = await client.get(
        "/api/v1/admin/ping",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert allowed.status_code == 200
    assert "admin" in allowed.json()["roles"]


@pytest.mark.asyncio
async def test_password_recovery_and_change_password(test_ctx) -> None:
    client, _, email_provider = test_ctx
    await client.post(
        "/api/v1/auth/register",
        json={
            "email": "recover@example.com",
            "password": "StrongPassword123",
            "display_name": "RecoverUser",
        },
    )
    # Unknown email returns same generic 200 response (enumeration protection)
    unknown = await client.post(
        "/api/v1/auth/forgot-password",
        json={"email": "nobody@example.com"},
    )
    assert unknown.status_code == 200

    known = await client.post(
        "/api/v1/auth/forgot-password",
        json={"email": "recover@example.com"},
    )
    assert known.status_code == 200
    reset_token = _code_from(email_provider.sent_messages[-1][2])

    reset = await client.post(
        "/api/v1/auth/reset-password",
        json={"token": reset_token, "new_password": "NewStrongPassword456"},
    )
    assert reset.status_code == 200

    login_new = await client.post(
        "/api/v1/auth/login",
        json={"email": "recover@example.com", "password": "NewStrongPassword456"},
    )
    assert login_new.status_code == 200
