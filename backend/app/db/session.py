from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from typing import Any

from sqlalchemy import text
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)

from app.config import get_settings


def build_engine() -> AsyncEngine:
    """Create the async SQLAlchemy engine with connection pooling."""
    settings = get_settings()
    return create_async_engine(
        settings.database_url,
        pool_size=settings.db_pool_size,
        max_overflow=settings.db_max_overflow,
        pool_timeout=settings.db_pool_timeout,
        pool_recycle=settings.db_pool_recycle,
        pool_pre_ping=True,
        echo=settings.db_echo,
    )


engine: AsyncEngine = build_engine()

AsyncSessionLocal = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
    autoflush=False,
)


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """FastAPI dependency yielding an async database session."""
    async with AsyncSessionLocal() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise


@asynccontextmanager
async def transaction_scope(session: AsyncSession) -> AsyncGenerator[AsyncSession, None]:
    """Explicit transaction boundary for multi-table atomic operations."""
    async with session.begin():
        yield session


async def check_db_health() -> dict[str, Any]:
    """Verify PostgreSQL connectivity and PostGIS extension availability."""
    async with AsyncSessionLocal() as session:
        await session.execute(text("SELECT 1"))
        postgis_row = await session.execute(
            text("SELECT extversion FROM pg_extension WHERE extname = 'postgis'")
        )
        postgis_version = postgis_row.scalar_one_or_none()
        return {
            "status": "ok" if postgis_version else "degraded",
            "database": "connected",
            "postgis_version": postgis_version,
        }
