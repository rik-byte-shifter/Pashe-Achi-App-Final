import uuid

import pytest
import pytest_asyncio
from geoalchemy2 import Geography
from httpx import ASGITransport, AsyncClient
from sqlalchemy import BigInteger, event
from sqlalchemy.dialects.postgresql import JSONB, UUID as PG_UUID
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.ext.compiler import compiles

from app.core.rate_limit import auth_write_rate_limiter, login_rate_limiter
from app.db.base import Base
from app.db.models import (
    AuditLog,
    AuthToken,
    BlockedUser,
    Device,
    EmergencyContact,
    NotificationJob,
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
    NotificationJob.__table__,
    AuditLog.__table__,
]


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
    engine = create_async_engine("sqlite+aiosqlite:///:memory:")

    @event.listens_for(engine.sync_engine, "connect")
    def _on_connect(dbapi_conn, _):
        for fn in ("AsBinary", "GeomFromEWKT", "ST_AsBinary", "ST_GeomFromEWKT", "ST_GeogFromText", "ST_AsEWKT"):
            dbapi_conn.create_function(fn, 1, lambda x: x)

    async with engine.begin() as conn:
        await conn.run_sync(_create_tables)
    maker = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    async def _override():
        async with maker() as s:
            yield s

    app.dependency_overrides[get_db] = _override
    app.dependency_overrides[get_email_provider] = lambda: ConsoleEmailProvider()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        yield client
    app.dependency_overrides.clear()
    await engine.dispose()


async def _register(client: AsyncClient, email: str, name: str) -> tuple[str, str]:
    r = await client.post(
        "/api/v1/auth/register",
        json={"email": email, "password": "Password123!", "display_name": name},
    )
    assert r.status_code == 201, r.text
    data = r.json()
    return data["access_token"], data["user"]["id"]


@pytest.mark.asyncio
async def test_connections_close_circle_and_sos_fanout(ctx: AsyncClient) -> None:
    alice_tok, alice_id = await _register(ctx, "alice@example.com", "Alice")
    bob_tok, bob_id = await _register(ctx, "bob@example.com", "Bob")
    eve_tok, _ = await _register(ctx, "eve@example.com", "Eve")

    alice_h = {"Authorization": f"Bearer {alice_tok}"}
    bob_h = {"Authorization": f"Bearer {bob_tok}"}
    eve_h = {"Authorization": f"Bearer {eve_tok}"}

    # 1. Alice searches for Bob
    search_r = await ctx.get("/api/v1/users/search?q=bob", headers=alice_h)
    assert search_r.status_code == 200
    results = search_r.json()
    assert any(u["id"] == bob_id and u["connection_status"] == "none" for u in results)

    # 2. Cannot add Bob to Close Circle before connecting
    pre_add = await ctx.post(
        "/api/v1/trusted-circles/members",
        headers=alice_h,
        json={"user_id": bob_id},
    )
    assert pre_add.status_code == 403

    # 3. Alice sends connection request to Bob; Bob sees it & accepts
    req_r = await ctx.post(
        "/api/v1/connections/request",
        headers=alice_h,
        json={"target_user_id": bob_id},
    )
    assert req_r.status_code == 201
    conn_id = req_r.json()["connection_id"]

    bob_conns = await ctx.get("/api/v1/connections", headers=bob_h)
    assert bob_conns.status_code == 200
    assert len(bob_conns.json()["incoming_requests"]) == 1

    acc_r = await ctx.post(f"/api/v1/connections/{conn_id}/accept", headers=bob_h)
    assert acc_r.status_code == 200
    assert acc_r.json()["status"] == "accepted"

    # 4. Alice adds Bob to her Close Circle
    add_r = await ctx.post(
        "/api/v1/trusted-circles/members",
        headers=alice_h,
        json={"user_id": bob_id},
    )
    assert add_r.status_code == 201
    assert bob_id in add_r.json()["member_ids"]
    assert any(m["user_id"] == bob_id and m["display_name"] == "Bob" for m in add_r.json()["members"])

    # Bob sees Alice in his "joined_circles"
    bob_overview = await ctx.get("/api/v1/trusted-circles/overview", headers=bob_h)
    assert bob_overview.status_code == 200
    assert any(c["owner_id"] == alice_id for c in bob_overview.json()["joined_circles"])

    # 5. Alice triggers SOS -> Bob is notified and sees it in Circle feed
    sos_id = str(uuid.uuid4())
    sos_r = await ctx.post(
        "/api/v1/sos",
        headers=alice_h,
        json={
            "id": sos_id,
            "event_type": "manual",
            "latitude": 23.8103,
            "longitude": 90.4125,
            "description": "Need help near Dhanmondi",
        },
    )
    assert sos_r.status_code == 201
    assert sos_r.json()["status"] == "notification_pending"

    # Bob's notifications contain the SOS alert with title/body/data
    bob_notifs = await ctx.get("/api/v1/notifications", headers=bob_h)
    assert bob_notifs.status_code == 200
    sos_notifs = [n for n in bob_notifs.json() if n["type"] == "sos_alert"]
    assert len(sos_notifs) == 1
    assert "Alice" in sos_notifs[0]["title"]
    assert sos_notifs[0]["data"]["sos_event_id"] == sos_id

    # Bob sees Alice's SOS in /sos/circle/feed
    feed_r = await ctx.get("/api/v1/sos/circle/feed", headers=bob_h)
    assert feed_r.status_code == 200
    feed = feed_r.json()
    assert len(feed) == 1
    assert feed[0]["id"] == sos_id
    assert feed[0]["sender_name"] == "Alice"
    assert feed[0]["latitude"] == pytest.approx(23.8103)

    # Eve (not in circle) does NOT see Alice's SOS and gets 403 on detail
    eve_feed = await ctx.get("/api/v1/sos/circle/feed", headers=eve_h)
    assert eve_feed.status_code == 200
    assert eve_feed.json() == []
    eve_detail = await ctx.get(f"/api/v1/sos/{sos_id}/detail", headers=eve_h)
    assert eve_detail.status_code == 403

    # Bob acknowledges Alice's SOS and views detail
    ack_r = await ctx.post(
        f"/api/v1/sos/{sos_id}/acknowledge",
        headers=bob_h,
        json={"note": "On my way!"},
    )
    assert ack_r.status_code == 200
    assert ack_r.json()["status"] == "acknowledged"

    detail_r = await ctx.get(f"/api/v1/sos/{sos_id}/detail", headers=bob_h)
    assert detail_r.status_code == 200
    assert len(detail_r.json()["acknowledgements"]) == 1
    assert detail_r.json()["acknowledgements"][0]["note"] == "On my way!"

    # Alice resolves SOS -> disappears from active feed
    res_r = await ctx.patch(f"/api/v1/sos/{sos_id}/resolve", headers=alice_h)
    assert res_r.status_code == 200
    assert res_r.json()["status"] == "resolved"

    active_feed_after = await ctx.get("/api/v1/sos/circle/feed?active_only=true", headers=bob_h)
    assert active_feed_after.json() == []
