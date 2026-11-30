import uuid
from datetime import datetime
from typing import Optional

from geoalchemy2 import Geography
from sqlalchemy import (
    CheckConstraint,
    DateTime,
    Float,
    ForeignKey,
    Index,
    SmallInteger,
    String,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, utc_now


class HazardSource(Base):
    __tablename__ = "hazard_sources"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    name: Mapped[str] = mapped_column(String(80), nullable=False, unique=True)
    source_type: Mapped[str] = mapped_column(String(40), nullable=False)
    base_url: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utc_now)


class RiskCell(Base):
    __tablename__ = "risk_cells"
    __table_args__ = (
        CheckConstraint("band IN ('unknown', 'few', 'moderate', 'high')", name="risk_cells_band_valid"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    geohash: Mapped[str] = mapped_column(String(12), nullable=False, unique=True)
    location: Mapped[object] = mapped_column(
        Geography(geometry_type="POINT", srid=4326, spatial_index=True), nullable=False
    )
    risk_score: Mapped[float] = mapped_column(Float, nullable=False, default=0.0)
    band: Mapped[str] = mapped_column(String(20), nullable=False, default="unknown")
    dominant_type: Mapped[str] = mapped_column(String(60), nullable=False, default="Other")
    hourly_distribution: Mapped[list] = mapped_column(JSONB, nullable=False, default=list)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now)


class FloodCell(Base):
    __tablename__ = "flood_cells"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    geohash: Mapped[str] = mapped_column(String(12), nullable=False, unique=True)
    location: Mapped[object] = mapped_column(
        Geography(geometry_type="POINT", srid=4326, spatial_index=True), nullable=False
    )
    depth_estimate_m: Mapped[float] = mapped_column(Float, nullable=False, default=0.0)
    predicted_risk: Mapped[float] = mapped_column(Float, nullable=False, default=0.0)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now)


class WeatherObservation(Base):
    __tablename__ = "weather_observations"
    __table_args__ = (
        Index("idx_weather_obs_observed_at", "observed_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    source_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True), ForeignKey("hazard_sources.id", ondelete="SET NULL"), nullable=True
    )
    location: Mapped[object] = mapped_column(
        Geography(geometry_type="POINT", srid=4326, spatial_index=True), nullable=False
    )
    rainfall_mm: Mapped[float] = mapped_column(Float, nullable=False, default=0.0)
    temperature_c: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    humidity_pct: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    wind_gust_kmh: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    aqi_approx_us: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    observed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utc_now)


class ResilienceScore(Base):
    __tablename__ = "resilience_scores"
    __table_args__ = (
        CheckConstraint("score BETWEEN 0 AND 100", name="resilience_scores_range"),
        Index("idx_resilience_division_recorded", "division", "recorded_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    division: Mapped[str] = mapped_column(String(40), nullable=False)
    score: Mapped[float] = mapped_column(Float, nullable=False)
    band: Mapped[str] = mapped_column(String(20), nullable=False)
    components_json: Mapped[dict] = mapped_column(JSONB, nullable=False, default=dict)
    calculation_version: Mapped[str] = mapped_column(String(20), nullable=False, default="v2")
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utc_now)


class HazardObservation(Base):
    __tablename__ = "hazard_observations"
    __table_args__ = (
        CheckConstraint("severity BETWEEN 1 AND 5", name="hazard_observations_severity_range"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    source_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True), ForeignKey("hazard_sources.id", ondelete="SET NULL"), nullable=True
    )
    hazard_type: Mapped[str] = mapped_column(String(50), nullable=False)
    location: Mapped[object] = mapped_column(
        Geography(geometry_type="POINT", srid=4326, spatial_index=True), nullable=False
    )
    severity: Mapped[int] = mapped_column(SmallInteger, nullable=False, default=1)
    summary: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    observed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utc_now)
