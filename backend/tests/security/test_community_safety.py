import uuid
from datetime import datetime, timedelta, timezone

import jwt
import pytest
import pytest_asyncio
from fastapi.testclient import TestClient
from geoalchemy2 import Geography
from httpx import ASGITransport, AsyncClient
from sqlalchemy import BigInteger, event, select
from sqlalchemy.dialects.postgresql import JSONB, UUID as PG_UUID
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.ext.compiler import compiles

from app.config import get_settings
from app.core.rate_limit import auth_write_rate_limiter, login_rate_limiter
from app.db.base import Base
from app.db.models import (
    AlertReport,
    AlertVote,
    AuditLog,
    AuthToken,
    BlockedUser,
    CheckinSession,
    Conversation,
    ConversationMember,
    DangerAlert,
    Device,
    EmergencyContact,
    EvidenceAuditLog,
    EvidenceMetadata,
    Message,
    MessageAttachment,
    ModerationAction,
    NotificationJob,
    RideSession,
    TrustedCircle,
    TrustedCircleMember,
    User,
    UserConnection,
    UserCredential,
    UserPreference,
    UserRole,
    UserSession,
)
from app.db.session import get_db
from app.integrations.email import ConsoleEmailProvider, get_email_provider
from app.main import app


@compiles(PG_UUID, "sqlite")
def _compile_uuid_sqlite(type_, compiler, **kw):
    return "CHAR(36)"


@compiles(JSONB, "sqlite")
def _compile_jsonb_sqlite(type_, compiler, **kw):
    return "TEXT"


@compiles(BigInteger, "sqlite")
def _compile_bigint_sqlite(type_, compiler, **kw):
    return "INTEGER"


@compiles(Geography, "sqlite")
def _compile_geo_sqlite(type_, compiler, **kw):
    return "TEXT"


TABLES = [
    User.__table__,
    UserCredential.__table__,
    UserRole.__table__,
    Device.__table__,
    UserSession.__table__,
    UserPreference.__table__,
    AuthToken.__table__,
    EmergencyContact.__table__,
    UserConnection.__table__,
    NotificationJob.__table__,
    DangerAlert.__table__,
    AlertVote.__table__,
    AlertReport.__table__,
    ModerationAction.__table__,
    Conversation.__table__,
    ConversationMember.__table__,
    Message.__table__,
    MessageAttachment.__table__,
    BlockedUser.__table__,
    TrustedCircle.__table__,
    TrustedCircleMember.__table__,
    RideSession.__table__,
    CheckinSession.__table__,
    EvidenceMetadata.__table__,
    EvidenceAuditLog.__table__,
    AuditLog.__table__,
]


def _setup_sqlite_engine():
    engine = create_async_engine("sqlite+aiosqlite:///:memory:")

    @event.listens_for(engine.sync_engine, "connect")
    def _on_connect(dbapi_conn, _):
        for fn in ("AsBinary", "GeomFromEWKT", "ST_AsBinary", "ST_GeomFromEWKT", "ST_GeogFromText", "ST_AsEWKT"):
            dbapi_conn.create_function(fn, 1, lambda x: x)

    return engine


def _create_tables(sync_conn) -> None:
    saved = []
    for table in TABLES:
        for col in table.columns:
            if isinstance(col.type, Geography) and col.type.spatial_index:
                saved.append(col.type)
                col.type.spatial_index = False
    try:
        Base.metadata.create_all(sync_conn, tables=TABLES)
    finally:
        for t in saved:
            t.spatial_index = True


@pytest_asyncio.fixture
async def ctx():
    login_rate_limiter.reset()
    auth_write_rate_limiter.reset()
    engine = _setup_sqlite_engine()
    async with engine.begin() as conn:
        await conn.run_sync(_create_tables)
    maker = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    async def _override():
        async with maker() as s:
            yield s

    app.dependency_overrides[get_db] = _override
    app.dependency_overrides[get_email_provider] = lambda: ConsoleEmailProvider()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        yield client, maker
    app.dependency_overrides.clear()
    await engine.dispose()


async def _reg(client: AsyncClient, email: str, name: str) -> tuple[str, uuid.UUID]:
    r = await client.post(
        "/api/v1/auth/register",
        json={"email": email, "password": "StrongPassword123", "display_name": name},
    )
    assert r.status_code == 201
    return r.json()["access_token"], uuid.UUID(r.json()["user"]["id"])


@pytest.mark.asyncio
async def test_anonymous_alert_waterlogging_duplicate_vote_and_moderation(ctx) -> None:
    client, maker = ctx
    tok1, uid1 = await _reg(client, "u1@example.com", "User1")
    tok2, uid2 = await _reg(client, "u2@example.com", "User2")
    mod_tok, mod_id = await _reg(client, "mod@example.com", "Mod")

    async with maker() as db:
        db.add(UserRole(user_id=mod_id, role="moderator"))
        await db.commit()

    # Create anonymous Waterlogging alert
    created = await client.post(
        "/api/v1/alerts",
        json={
            "alert_type": "Waterlogging",
            "title": "Waist-deep water near Shantinagar",
            "description": "Road impassable for rickshaws",
            "latitude": 23.738,
            "longitude": 90.414,
            "severity": 4,
            "water_depth_level": 3,
            "is_anonymous": True,
        },
        headers={"Authorization": f"Bearer {tok1}"},
    )
    assert created.status_code == 201
    alert = created.json()
    assert alert["reporter_id"] is None
    assert alert["water_depth_level"] == 3

    # Nearby search returns alert without exposing reporter_id
    nearby = await client.get(
        "/api/v1/alerts/nearby?lat=23.74&lng=90.41&radius_km=5&limit=10&offset=0",
        headers={"Authorization": f"Bearer {tok2}"},
    )
    assert nearby.status_code == 200
    assert len(nearby.json()) == 1
    assert nearby.json()[0]["reporter_id"] is None

    # Vote once succeeds, duplicate vote returns 409
    alert_id = alert["id"]
    v1 = await client.post(
        f"/api/v1/alerts/{alert_id}/vote",
        json={"choice": "confirm"},
        headers={"Authorization": f"Bearer {tok2}"},
    )
    assert v1.status_code == 200 and v1.json()["confirm_count"] == 1

    v_dup = await client.post(
        f"/api/v1/alerts/{alert_id}/vote",
        json={"choice": "deny"},
        headers={"Authorization": f"Bearer {tok2}"},
    )
    assert v_dup.status_code == 409

    # Non-moderator cannot moderate
    mod_forbidden = await client.post(
        f"/api/v1/admin/alerts/{alert_id}/reject",
        headers={"Authorization": f"Bearer {tok2}"},
    )
    assert mod_forbidden.status_code == 403

    # Moderator can resolve alert
    mod_ok = await client.post(
        f"/api/v1/admin/alerts/{alert_id}/resolve",
        json={"reason": "Verified cleared"},
        headers={"Authorization": f"Bearer {mod_tok}"},
    )
    assert mod_ok.status_code == 200
    assert mod_ok.json()["status"] == "resolved"


@pytest.mark.asyncio
async def test_chat_membership_pagination_and_blocking_on_rest(ctx) -> None:
    client, _ = ctx
    tok_a, uid_a = await _reg(client, "a@example.com", "Alice")
    tok_b, uid_b = await _reg(client, "b@example.com", "Bob")
    tok_c, _ = await _reg(client, "c@example.com", "Charlie")

    conv = await client.post(
        "/api/v1/chats",
        json={"peer_user_id": str(uid_b)},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    assert conv.status_code == 201
    chat_id = conv.json()["id"]

    # Send 3 messages and test pagination
    for i in range(3):
        m = await client.post(
            f"/api/v1/chats/{chat_id}/messages",
            json={"message_type": "text", "ciphertext": f"msg-{i}"},
            headers={"Authorization": f"Bearer {tok_a}"},
        )
        assert m.status_code == 201

    page = await client.get(
        f"/api/v1/chats/{chat_id}/messages?limit=2&offset=0",
        headers={"Authorization": f"Bearer {tok_b}"},
    )
    assert page.status_code == 200 and len(page.json()) == 2

    # Non-member denied
    assert (
        await client.get(
            f"/api/v1/chats/{chat_id}/messages",
            headers={"Authorization": f"Bearer {tok_c}"},
        )
    ).status_code == 403

    # Blocking enforces 403 on REST send & list
    await client.post(
        f"/api/v1/users/{uid_a}/block",
        headers={"Authorization": f"Bearer {tok_b}"},
    )
    blocked_send = await client.post(
        f"/api/v1/chats/{chat_id}/messages",
        json={"message_type": "text", "ciphertext": "hello?"},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    assert blocked_send.status_code == 403


def test_websocket_chat_enforces_membership_and_blocking() -> None:
    import asyncio as _asyncio

    engine = _setup_sqlite_engine()

    async def _init():
        async with engine.begin() as conn:
            await conn.run_sync(_create_tables)

    _asyncio.run(_init())
    maker = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    async def _override():
        async with maker() as s:
            yield s

    app.dependency_overrides[get_db] = _override
    app.dependency_overrides[get_email_provider] = lambda: ConsoleEmailProvider()

    with TestClient(app) as tc:
        a = tc.post("/api/v1/auth/register", json={"email": "wa@e.com", "password": "StrongPassword123", "display_name": "A"}).json()
        b = tc.post("/api/v1/auth/register", json={"email": "wb@e.com", "password": "StrongPassword123", "display_name": "B"}).json()
        c = tc.post("/api/v1/auth/register", json={"email": "wc@e.com", "password": "StrongPassword123", "display_name": "C"}).json()

        chat_id = tc.post(
            "/api/v1/chats",
            json={"peer_user_id": b["user"]["id"]},
            headers={"Authorization": f"Bearer {a['access_token']}"},
        ).json()["id"]

        # Non-member rejected on WS
        with tc.websocket_connect(f"/ws?token={c['access_token']}") as ws:
            ws.send_json({"action": "subscribe", "channel": f"chat:{chat_id}"})
            assert ws.receive_json()["error"] == "forbidden"

        # Block A -> WS rejects A
        tc.post(f"/api/v1/users/{a['user']['id']}/block", headers={"Authorization": f"Bearer {b['access_token']}"})
        with tc.websocket_connect(f"/ws?token={a['access_token']}") as ws:
            ws.send_json({"action": "subscribe", "channel": f"chat:{chat_id}"})
            assert ws.receive_json()["error"] == "forbidden"

    app.dependency_overrides.clear()
    _asyncio.run(engine.dispose())


@pytest.mark.asyncio
async def test_contacts_isolation_and_womens_safety_flows(ctx) -> None:
    client, maker = ctx
    tok_a, _ = await _reg(client, "sa@example.com", "SafetyA")
    tok_b, _ = await _reg(client, "sb@example.com", "SafetyB")

    # Emergency contact isolation
    c_res = await client.post(
        "/api/v1/contacts",
        json={"contact_name": "Mom", "phone_number": "+8801711000001", "priority": 1},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    assert c_res.status_code == 201
    contact_id = c_res.json()["id"]
    assert (
        await client.delete(
            f"/api/v1/contacts/{contact_id}",
            headers={"Authorization": f"Bearer {tok_b}"},
        )
    ).status_code == 404

    # Trusted Circle + Expiring Invite
    circle = await client.post(
        "/api/v1/trusted-circles",
        json={"name": "Family"},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    cid = circle.json()["id"]

    expired_invite = jwt.encode(
        {
            "purpose": "circle_invite",
            "cid": cid,
            "exp": int((datetime.now(timezone.utc) - timedelta(minutes=5)).timestamp()),
        },
        get_settings().jwt_secret_key,
        algorithm="HS256",
    )
    assert (
        await client.post(
            "/api/v1/trusted-circles/join",
            json={"invite_token": expired_invite},
            headers={"Authorization": f"Bearer {tok_b}"},
        )
    ).status_code == 400

    invite = await client.post(
        f"/api/v1/trusted-circles/{cid}/invite",
        json={"expires_in_minutes": 10},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    joined = await client.post(
        "/api/v1/trusted-circles/join",
        json={"invite_token": invite.json()["invite_token"]},
        headers={"Authorization": f"Bearer {tok_b}"},
    )
    assert joined.status_code == 200

    # Encrypted Evidence Metadata + Audit Log + Owner-only
    ev = await client.post(
        "/api/v1/evidence/metadata",
        json={
            "kind": "photo",
            "encrypted_object_ref": "local://vault/17000001.bin",
            "sha256_checksum": "a" * 64,
            "chain_hash": "b" * 64,
        },
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    assert ev.status_code == 201
    async with maker() as db:
        raw_ev = await db.scalar(select(EvidenceMetadata))
        assert raw_ev.encrypted_object_ref != "local://vault/17000001.bin"
        audit_ev = await db.scalar(select(EvidenceAuditLog))
        assert audit_ev is not None and audit_ev.action == "evidence.created"

    # User B cannot see User A's evidence
    b_ev = await client.get("/api/v1/evidence/metadata", headers={"Authorization": f"Bearer {tok_b}"})
    assert b_ev.status_code == 200 and b_ev.json() == []

    # Check-in & Ride lifecycle
    chk = await client.post(
        "/api/v1/checkins",
        json={"due_at": (datetime.now(timezone.utc) + timedelta(minutes=30)).isoformat()},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    assert chk.status_code == 201
    assert (
        await client.post(
            f"/api/v1/checkins/{chk.json()['id']}/complete",
            headers={"Authorization": f"Bearer {tok_a}"},
        )
    ).json()["status"] == "completed"

    ride = await client.post(
        "/api/v1/rides",
        json={"vehicle_type": "cng", "destination": "Dhanmondi"},
        headers={"Authorization": f"Bearer {tok_a}"},
    )
    assert ride.status_code == 201
    assert (
        await client.post(
            f"/api/v1/rides/{ride.json()['id']}/complete",
            headers={"Authorization": f"Bearer {tok_a}"},
        )
    ).json()["status"] == "completed"
