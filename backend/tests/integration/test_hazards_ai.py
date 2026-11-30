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
    DangerAlert,
    Device,
    FloodCell,
    HazardObservation,
    HazardSource,
    ModelEvaluation,
    ResilienceScore,
    RiskCell,
    User,
    UserCredential,
    UserPreference,
    UserRole,
    UserSession,
    WeatherObservation,
)
from app.db.session import get_db
from app.integrations.ai_providers import AiProviderRouter, redact_sensitive_text
from app.integrations.email import ConsoleEmailProvider, get_email_provider
from app.main import app
from app.services.assistant_service import AssistantService
from app.services.geo_service import (
    circle_to_polygon,
    count_hazard_crossings,
    haversine_km,
    point_in_polygon,
    validate_wgs84,
)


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
    DangerAlert.__table__,
    AlertVote.__table__,
    HazardSource.__table__,
    RiskCell.__table__,
    FloodCell.__table__,
    WeatherObservation.__table__,
    ResilienceScore.__table__,
    HazardObservation.__table__,
    ModelEvaluation.__table__,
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
    AssistantService._user_limiter.reset()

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
        json={"email": email, "password": "StrongPassword123", "display_name": "Tester"},
    )
    assert r.status_code == 201
    return r.json()["access_token"], uuid.UUID(r.json()["user"]["id"])


def test_geospatial_calculations_and_crs_validation() -> None:
    assert validate_wgs84(23.8103, 90.4125, "EPSG:4326") == (23.8103, 90.4125)
    with pytest.raises(Exception):
        validate_wgs84(23.8103, 90.4125, "EPSG:3857")

    # Dhaka to Chattogram ~ 215-225 km
    dist = haversine_km(23.8103, 90.4125, 22.3569, 91.7832)
    assert 200.0 < dist < 240.0

    square = [(23.80, 90.40), (23.82, 90.40), (23.82, 90.42), (23.80, 90.42)]
    assert point_in_polygon(23.81, 90.41, square) is True
    assert point_in_polygon(23.85, 90.45, square) is False

    ring = circle_to_polygon(23.81, 90.41, 200.0, steps=8)
    assert ring[0] == ring[-1] and len(ring) == 9

    crossings = count_hazard_crossings(
        [(23.80, 90.40), (23.81, 90.41), (23.82, 90.42)],
        [(23.81, 90.41, 150.0)],
    )
    assert crossings == 1


@pytest.mark.asyncio
async def test_hazards_facilities_waterlogging_and_safer_route(ctx) -> None:
    client, _ = ctx
    token, _ = await _reg(client, "haz@example.com")
    headers = {"Authorization": f"Bearer {token}"}

    # Report waterlogging nearby
    await client.post(
        "/api/v1/alerts",
        json={
            "alert_type": "Waterlogging",
            "title": "Waterlogging at Shahbag",
            "description": "Knee deep",
            "latitude": 23.738,
            "longitude": 90.396,
            "severity": 4,
            "water_depth_level": 2,
        },
        headers=headers,
    )

    haz = await client.get("/api/v1/hazards/current?lat=23.738&lng=90.396", headers=headers)
    assert haz.status_code == 200
    assert haz.json()["crs"] == "EPSG:4326"
    assert len(haz.json()["components"]) == 4

    bad_crs = await client.get("/api/v1/hazards/current?lat=23.738&lng=90.396&crs=EPSG:3857", headers=headers)
    assert bad_crs.status_code == 422

    fac = await client.get("/api/v1/facilities/nearby?lat=23.738&lng=90.396&kind=hospital", headers=headers)
    assert fac.status_code == 200
    assert fac.json()[0]["kind"] == "hospital"

    divs = await client.get("/api/v1/resilience/divisions", headers=headers)
    assert divs.status_code == 200 and len(divs.json()) == 8

    route = await client.post(
        "/api/v1/routes/safer",
        json={"from_lat": 23.732, "from_lng": 90.395, "to_lat": 23.744, "to_lng": 90.402},
        headers=headers,
    )
    assert route.status_code == 200
    assert len(route.json()["points"]) >= 2


@pytest.mark.asyncio
async def test_ai_fallback_pii_redaction_and_tool_authorization(ctx) -> None:
    client, maker = ctx
    token, uid = await _reg(client, "ai@example.com")
    headers = {"Authorization": f"Bearer {token}"}

    # PII redaction check
    redacted = redact_sensitive_text("Call 01712345678 or email test@example.com at 23.81034, 90.41251")
    assert "01712345678" not in redacted
    assert "test@example.com" not in redacted
    assert "23.81034" not in redacted

    # Provider fallback chain: Gemini fails -> Groq succeeds
    class _FailAdapter:
        name = "gemini"
        async def complete(self, *, system_prompt: str, user_prompt: str):
            raise RuntimeError("timeout")

    class _OkAdapter:
        name = "groq"
        async def complete(self, *, system_prompt: str, user_prompt: str):
            return "Call 999 or move to higher ground."

    router = AiProviderRouter(adapters=[_FailAdapter(), _OkAdapter()])
    res = await router.generate(system_prompt="sys", user_prompt="Help me 01712345678")
    assert res is not None and res.provider == "groq"

    # Offline KB fallback when no provider keys are configured
    chat_en = await client.post(
        "/api/v1/assistant/chat",
        json={"message": "There is a fire and danger near me!", "language": "en"},
        headers=headers,
    )
    assert chat_en.status_code == 200
    assert chat_en.json()["provider"] == "offline_kb"
    assert chat_en.json()["crisis"] is True
    for num in ("999", "109", "102", "1098"):
        assert num in chat_en.json()["reply"]

    # Tool argument validation & authorization
    ok_tool = await client.post(
        "/api/v1/assistant/tools",
        json={"tool_name": "nearest_safe_places", "arguments": {"lat": 23.738, "lng": 90.396, "kind": "police"}},
        headers=headers,
    )
    assert ok_tool.status_code == 200
    assert ok_tool.json()["places"][0]["kind"] == "police"

    bad_tool = await client.post(
        "/api/v1/assistant/tools",
        json={"tool_name": "dump_users_table", "arguments": {}},
        headers=headers,
    )
    assert bad_tool.status_code == 422

    bad_args = await client.post(
        "/api/v1/assistant/tools",
        json={"tool_name": "nearest_safe_places", "arguments": {"lat": 999.0, "lng": 90.0}},
        headers=headers,
    )
    assert bad_args.status_code == 422

    # ML evaluation tracking (admin-only write, authenticated read)
    forbidden_eval = await client.post(
        "/api/v1/ml/evaluations",
        json={"model_name": "flood_lstm", "model_version": "1.0.0", "dataset": "bd_rain", "metric_name": "f1", "metric_value": 0.91},
        headers=headers,
    )
    assert forbidden_eval.status_code == 403

    async with maker() as db:
        db.add(UserRole(user_id=uid, role="admin"))
        await db.commit()

    ok_eval = await client.post(
        "/api/v1/ml/evaluations",
        json={"model_name": "flood_lstm", "model_version": "1.0.0", "dataset": "bd_rain", "metric_name": "f1", "metric_value": 0.91},
        headers=headers,
    )
    assert ok_eval.status_code == 201
    list_eval = await client.get("/api/v1/ml/evaluations", headers=headers)
    assert list_eval.status_code == 200 and len(list_eval.json()) == 1
