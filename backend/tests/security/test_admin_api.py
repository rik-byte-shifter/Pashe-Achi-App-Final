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
    AlertVote,
    AuditLog,
    AuthToken,
    BlockedUser,
    DangerAlert,
    Device,
    EmergencyContact,
    NotificationJob,
    SosEvent,
    SosLocation,
    SosRecipient,
    SosEventLog,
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
    SosRecipient.__table__,
    SosEventLog.__table__,
    DangerAlert.__table__,
    AlertVote.__table__,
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
        yield client, maker
    app.dependency_overrides.clear()
    await engine.dispose()


async def _reg(client: AsyncClient, email: str) -> tuple[str, uuid.UUID]:
    r = await client.post(
        "/api/v1/auth/register",
        json={"email": email, "password": "StrongPassword123", "display_name": email.split("@")[0]},
    )
    assert r.status_code == 201
    return r.json()["access_token"], uuid.UUID(r.json()["user"]["id"])


@pytest.mark.asyncio
async def test_admin_dashboard_endpoints_rbac_pagination_and_audit(ctx) -> None:
    client, maker = ctx
    user_tok, user_id = await _reg(client, "citizen@example.com")
    admin_tok, admin_id = await _reg(client, "admin_dash@example.com")

    async with maker() as db:
        db.add(UserRole(user_id=admin_id, role="admin"))
        await db.commit()

    # Citizen denied on overview, sos, users, audit-logs
    assert (await client.get("/api/v1/admin/overview", headers={"Authorization": f"Bearer {user_tok}"})).status_code == 403
    assert (await client.get("/api/v1/admin/users", headers={"Authorization": f"Bearer {user_tok}"})).status_code == 403

    # Citizen creates an SOS
    sos_id = str(uuid.uuid4())
    await client.post(
        "/api/v1/sos",
        json={"id": sos_id, "event_type": "manual", "latitude": 23.81, "longitude": 90.41},
        headers={"Authorization": f"Bearer {user_tok}"},
    )

    admin_hdr = {"Authorization": f"Bearer {admin_tok}"}
    ov = await client.get("/api/v1/admin/overview", headers=admin_hdr)
    assert ov.status_code == 200
    assert ov.json()["active_sos"] == 1
    assert ov.json()["total_users"] == 2

    live = await client.get("/api/v1/admin/sos?view=live&limit=10&offset=0", headers=admin_hdr)
    assert live.status_code == 200 and len(live.json()) == 1

    # Grant moderator role -> audit log recorded
    grant = await client.post(
        f"/api/v1/admin/users/{user_id}/roles",
        json={"role": "moderator", "action": "grant"},
        headers=admin_hdr,
    )
    assert grant.status_code == 200
    assert "moderator" in grant.json()["roles"]

    logs = await client.get("/api/v1/admin/audit-logs?limit=10&offset=0", headers=admin_hdr)
    assert logs.status_code == 200
    assert any(item["action"] == "admin.role_grant" for item in logs.json())
