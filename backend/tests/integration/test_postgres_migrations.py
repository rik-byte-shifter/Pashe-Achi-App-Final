import os
import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import text

from app.db.session import check_db_health


RUN_PG_TESTS = os.getenv("RUN_POSTGRES_TESTS", "0") == "1"


@pytest.mark.skipif(
    not RUN_PG_TESTS,
    reason="Set RUN_POSTGRES_TESTS=1 with a running PostgreSQL+PostGIS instance to run live DB tests.",
)
@pytest.mark.asyncio
async def test_alembic_upgrade_downgrade_and_health() -> None:
    cfg = Config("alembic.ini")
    command.upgrade(cfg, "head")
    health = await check_db_health()
    assert health["status"] == "ok"
    assert health["postgis_version"] is not None

    from app.db.session import AsyncSessionLocal

    async with AsyncSessionLocal() as session:
        count = await session.scalar(
            text(
                "SELECT count(*) FROM information_schema.tables "
                "WHERE table_schema = 'public' AND table_type = 'BASE TABLE'"
            )
        )
        assert count is not None and count >= 42

    command.downgrade(cfg, "base")
    command.upgrade(cfg, "head")
