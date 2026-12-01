import asyncio
import hashlib
import uuid
from datetime import datetime, timedelta, timezone

import pytest
import pytest_asyncio
from fastapi.testclient import TestClient
from geoalchemy2 import Geography
from httpx import ASGITransport, AsyncClient
from sqlalchemy import BigInteger, event, select
from sqlalchemy.dialects.postgresql import JSONB, UUID as PG_UUID
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.ext.compiler import compiles

from app.core.rate_limit import auth_write_rate_limiter, login_rate_limiter
from app.core.security import encrypt_sensitive
from app.db.base import Base
from app.db.models import (
    AuditLog,
    AuthToken,
    BlockedUser,
    Device,
    EmergencyContact,
    NotificationAttempt,
    NotificationJob,
    PushSubscription,
    SosAcknowledgement,
    SosEvent,
    SosEventLog,
    SosLocation,
    SosRecipient,
    SosShare,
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
from app.integrations.push import PushDispatchResult
from app.main import app
from app.workers.notification_worker import NotificationWorker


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


def _register_sqlite_geo_funcs(engine) -> None:
    @event.listens_for(engine.sync_engine, "connect")
    def _on_connect(dbapi_conn, _connection_record):
        dbapi_conn.create_function("AsBinary", 1, lambda x: x)
        dbapi_conn.create_function("GeomFromEWKT", 1, lambda x: x)
        dbapi_conn.create_function("ST_AsBinary", 1, lambda x: x)
        dbapi_conn.create_function("ST_GeomFromEWKT", 1, lambda x: x)
        dbapi_conn.create_function("ST_GeogFromText", 1, lambda x: x)
        dbapi_conn.create_function("ST_AsEWKT", 1, lambda x: x)


def _create_sqlite_tables(sync_conn) -> None:
    saved = []
    for table in SOS_TABLES:
        for col in table.columns:
            if isinstance(col.type, Geography) and col.type.spatial_index:
                saved.append(col.type)
                col.type.spatial_index = False
    try:
        Base.metadata.create_all(sync_conn, tables=SOS_TABLES)
    finally:
        for t in saved:
            t.spatial_index = True


SOS_TABLES = [
    User.__table__,
    UserCredential.__table__,
    UserRole.__table__,
    Device.__table__,
    UserSession.__table__,
    UserPreference.__table__,
    AuthToken.__table__,
    EmergencyContact.__table__,
    BlockedUser.__table__,
    UserConnection.__table__,
    TrustedCircle.__table__,
    TrustedCircleMember.__table__,
    SosEvent.__table__,
    SosLocation.__table__,
    SosShare.__table__,
    SosRecipient.__table__,
    SosAcknowledgement.__table__,
    SosEventLog.__table__,
    PushSubscription.__table__,
    NotificationJob.__table__,
    NotificationAttempt.__table__,
    AuditLog.__table__,
]


class _FlakyPushProvider:
    def __init__(self, fail_times: int = 1) -> None:
        self.fail_times = fail_times
        self.calls = 0

    async def send(self, *, user_id: str, endpoint: str | None, payload: dict) -> PushDispatchResult:
        self.calls += 1
        if self.calls <= self.fail_times:
            return PushDispatchResult(accepted=False, channel="unifiedpush", error="Temporary 503")
        return PushDispatchResult(accepted=True, channel="unifiedpush")


@pytest_asyncio.fixture
async def sos_ctx():
    login_rate_limiter.reset()
    auth_write_rate_limiter.reset()

    engine = create_async_engine("sqlite+aiosqlite:///:memory:")
    _register_sqlite_geo_funcs(engine)
    async with engine.begin() as conn:
        await conn.run_sync(_create_sqlite_tables)

    session_maker = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    async def _override_get_db():
        async with session_maker() as session:
            yield session

    app.dependency_overrides[get_db] = _override_get_db
    app.dependency_overrides[get_email_provider] = lambda: ConsoleEmailProvider()

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        yield client, session_maker

    app.dependency_overrides.clear()
    await engine.dispose()


async def _register(client: AsyncClient, email: str, name: str) -> tuple[str, uuid.UUID]:
    res = await client.post(
        "/api/v1/auth/register",
        json={"email": email, "password": "StrongPassword123", "display_name": name},
    )
    assert res.status_code == 201
    data = res.json()
    return data["access_token"], uuid.UUID(data["user"]["id"])


@pytest.mark.asyncio
async def test_sos_duplicate_and_concurrent_idempotency(sos_ctx) -> None:
    client, session_maker = sos_ctx
    token, _ = await _register(client, "owner@example.com", "Owner")

    sos_id = str(uuid.uuid4())
    payload = {
        "id": sos_id,
        "event_type": "manual",
        "latitude": 23.8103,
        "longitude": 90.4125,
        "accuracy_meters": 10.0,
        "is_stealth": False,
    }
    headers = {"Authorization": f"Bearer {token}"}

    # Concurrent duplicate requests with the same UUID
    r1, r2 = await asyncio.gather(
        client.post("/api/v1/sos", json=payload, headers=headers),
        client.post("/api/v1/sos", json=payload, headers=headers),
    )
    assert {r1.status_code, r2.status_code} <= {200, 201}
    assert r1.json()["id"] == sos_id
    assert r2.json()["id"] == sos_id

    # Sequential retry returns 200 idempotently
    r3 = await client.post("/api/v1/sos", json=payload, headers=headers)
    assert r3.status_code == 200
    assert r3.json()["status"] == "received_by_server"

    async with session_maker() as db:
        rows = (await db.scalars(select(SosEvent))).all()
        assert len(rows) == 1


@pytest.mark.asyncio
async def test_sos_offline_sync_and_location_freshness(sos_ctx) -> None:
    client, _ = sos_ctx
    token, _ = await _register(client, "offline@example.com", "OfflineUser")
    headers = {"Authorization": f"Bearer {token}"}

    # Initial offline-queued SOS with older captured_at succeeds
    sos_id = str(uuid.uuid4())
    old_ts = (datetime.now(timezone.utc) - timedelta(hours=2)).isoformat()
    created = await client.post(
        "/api/v1/sos",
        json={
            "id": sos_id,
            "event_type": "stealth",
            "latitude": 23.75,
            "longitude": 90.38,
            "captured_at": old_ts,
            "is_stealth": True,
        },
        headers=headers,
    )
    assert created.status_code == 201

    # Stale (>24h) live location update is rejected
    stale_ts = (datetime.now(timezone.utc) - timedelta(hours=30)).isoformat()
    stale = await client.post(
        f"/api/v1/sos/{sos_id}/locations",
        json={"latitude": 23.76, "longitude": 90.39, "captured_at": stale_ts},
        headers=headers,
    )
    assert stale.status_code == 422

    # Fresh live location update succeeds
    fresh = await client.post(
        f"/api/v1/sos/{sos_id}/locations",
        json={
            "latitude": 23.76,
            "longitude": 90.39,
            "captured_at": datetime.now(timezone.utc).isoformat(),
        },
        headers=headers,
    )
    assert fresh.status_code == 201


@pytest.mark.asyncio
async def test_unauthorized_tracking_and_share_link_expiry_revocation(sos_ctx) -> None:
    client, session_maker = sos_ctx
    owner_token, owner_id = await _register(client, "alice@example.com", "Alice")
    contact_token, contact_id = await _register(client, "bob@example.com", "Bob")
    stranger_token, _ = await _register(client, "eve@example.com", "Eve")

    # Link Bob as Alice's emergency contact
    bob_phone = "8801711111111"
    bob_hash = hashlib.sha256(bob_phone.encode()).hexdigest()
    async with session_maker() as db:
        bob = await db.get(User, contact_id)
        bob.phone_hash = bob_hash
        db.add(
            EmergencyContact(
                user_id=owner_id,
                contact_name="Bob",
                phone_encrypted=encrypt_sensitive(bob_phone),
                phone_hash=bob_hash,
                priority=1,
            )
        )
        await db.commit()

    sos_id = str(uuid.uuid4())
    create_res = await client.post(
        "/api/v1/sos",
        json={"id": sos_id, "event_type": "fall", "latitude": 23.81, "longitude": 90.41, "is_automatic": True},
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert create_res.status_code == 201
    assert create_res.json()["status"] == "notification_pending"

    # Stranger denied
    assert (
        await client.get(f"/api/v1/sos/{sos_id}", headers={"Authorization": f"Bearer {stranger_token}"})
    ).status_code == 403
    assert (
        await client.get(
            f"/api/v1/sos/{sos_id}/locations",
            headers={"Authorization": f"Bearer {stranger_token}"},
        )
    ).status_code == 403

    # Linked contact allowed & can acknowledge
    assert (
        await client.get(f"/api/v1/sos/{sos_id}", headers={"Authorization": f"Bearer {contact_token}"})
    ).status_code == 200
    ack = await client.post(
        f"/api/v1/sos/{sos_id}/acknowledge",
        json={"note": "On my way"},
        headers={"Authorization": f"Bearer {contact_token}"},
    )
    assert ack.status_code == 200
    assert ack.json()["status"] == "acknowledged"

    # Share link creation, public read, and revocation
    share_res = await client.post(
        f"/api/v1/sos/{sos_id}/share",
        json={"expires_in_minutes": 60},
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert share_res.status_code == 201
    share_token = share_res.json()["share_token"]

    pub_ok = await client.get(f"/api/v1/public/sos-share/{share_token}")
    assert pub_ok.status_code == 200
    assert "user_id" not in pub_ok.json()

    await client.delete(
        f"/api/v1/sos/{sos_id}/share",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    pub_revoked = await client.get(f"/api/v1/public/sos-share/{share_token}")
    assert pub_revoked.status_code == 410

    # Resolve SOS
    resolved = await client.patch(
        f"/api/v1/sos/{sos_id}/resolve",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert resolved.status_code == 200
    assert resolved.json()["status"] == "resolved"


@pytest.mark.asyncio
async def test_notification_worker_backoff_recovery_and_permanent_failure(sos_ctx) -> None:
    client, session_maker = sos_ctx
    owner_token, owner_id = await _register(client, "sos_owner@example.com", "Owner")
    _, contact_id = await _register(client, "sos_contact@example.com", "Contact")

    phone = "8801722222222"
    p_hash = hashlib.sha256(phone.encode()).hexdigest()
    async with session_maker() as db:
        c = await db.get(User, contact_id)
        c.phone_hash = p_hash
        db.add(
            EmergencyContact(
                user_id=owner_id,
                contact_name="Contact",
                phone_encrypted=encrypt_sensitive(phone),
                phone_hash=p_hash,
            )
        )
        await db.commit()

    sos_id = uuid.uuid4()
    await client.post(
        "/api/v1/sos",
        json={"id": str(sos_id), "event_type": "crash", "latitude": 23.81, "longitude": 90.41},
        headers={"Authorization": f"Bearer {owner_token}"},
    )

    flaky = _FlakyPushProvider(fail_times=1)
    async with session_maker() as db:
        worker = NotificationWorker(db, flaky, max_attempts=3)
        # Attempt 1 fails -> scheduled for backoff retry
        s1 = await worker.process_due_jobs()
        assert s1["retried"] == 1
        sos_row = await db.get(SosEvent, sos_id)
        assert sos_row.status == "notification_pending"

        # Fast-forward next_attempt_at to simulate backoff elapsed
        job = await db.scalar(select(NotificationJob))
        job.next_attempt_at = datetime.now(timezone.utc) - timedelta(seconds=1)
        await db.commit()

        # Attempt 2 succeeds -> status becomes notification_accepted
        s2 = await worker.process_due_jobs()
        assert s2["accepted"] == 1
        await db.refresh(sos_row)
        assert sos_row.status == "notification_accepted"
        attempts = (await db.scalars(select(NotificationAttempt))).all()
        assert len(attempts) == 2

    # Permanent failure scenario (max_attempts=1)
    sos_id_2 = uuid.uuid4()
    await client.post(
        "/api/v1/sos",
        json={"id": str(sos_id_2), "event_type": "manual", "latitude": 23.81, "longitude": 90.41},
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    always_fail = _FlakyPushProvider(fail_times=99)
    async with session_maker() as db:
        worker = NotificationWorker(db, always_fail, max_attempts=1)
        s3 = await worker.process_due_jobs()
        assert s3["failed"] == 1
        sos_row_2 = await db.get(SosEvent, sos_id_2)
        assert sos_row_2.status == "failed"


def test_websocket_authorization_denies_stranger_and_allows_owner() -> None:
    """Verify WebSocket channel authorization rejects unauthorized SOS subscribers."""
    async_engine = create_async_engine("sqlite+aiosqlite:///:memory:")
    _register_sqlite_geo_funcs(async_engine)
    import asyncio as _asyncio

    async def _init():
        async with async_engine.begin() as conn:
            await conn.run_sync(_create_sqlite_tables)

    _asyncio.run(_init())
    async_maker = async_sessionmaker(bind=async_engine, class_=AsyncSession, expire_on_commit=False)

    async def _override():
        async with async_maker() as s:
            yield s

    app.dependency_overrides[get_db] = _override
    app.dependency_overrides[get_email_provider] = lambda: ConsoleEmailProvider()

    with TestClient(app) as tc:
        owner = tc.post(
            "/api/v1/auth/register",
            json={"email": "ws_owner@example.com", "password": "StrongPassword123", "display_name": "WsOwner"},
        ).json()
        stranger = tc.post(
            "/api/v1/auth/register",
            json={"email": "ws_stranger@example.com", "password": "StrongPassword123", "display_name": "WsEve"},
        ).json()

        sos_id = str(uuid.uuid4())
        tc.post(
            "/api/v1/sos",
            json={"id": sos_id, "event_type": "manual", "latitude": 23.8, "longitude": 90.4},
            headers={"Authorization": f"Bearer {owner['access_token']}"},
        )

        with tc.websocket_connect(f"/ws?token={stranger['access_token']}") as ws:
            ws.send_json({"action": "subscribe", "channel": f"sos:{sos_id}"})
            reply = ws.receive_json()
            assert reply["error"] == "forbidden"

        with tc.websocket_connect(f"/ws?token={owner['access_token']}") as ws:
            ws.send_json({"action": "subscribe", "channel": f"sos:{sos_id}"})
            reply = ws.receive_json()
            assert reply["subscribed"] == f"sos:{sos_id}"

    app.dependency_overrides.clear()
    _asyncio.run(async_engine.dispose())
