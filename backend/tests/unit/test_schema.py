from geoalchemy2 import Geography
from sqlalchemy import DateTime
from sqlalchemy.dialects.postgresql import UUID

from app.core.security import decrypt_sensitive, encrypt_sensitive
from app.db.base import Base
import app.db.models  # noqa: F401


EXPECTED_TABLES = {
    # Identity
    "users",
    "user_credentials",
    "user_sessions",
    "user_roles",
    "devices",
    "user_preferences",
    "emergency_contacts",
    "user_connections",
    "auth_tokens",
    # SOS
    "sos_events",
    "sos_locations",
    "sos_shares",
    "sos_recipients",
    "sos_acknowledgements",
    "sos_event_logs",
    # Community
    "danger_alerts",
    "alert_votes",
    "alert_reports",
    "alert_media",
    "moderation_actions",
    "user_reports",
    # Chat
    "conversations",
    "conversation_members",
    "messages",
    "message_attachments",
    "blocked_users",
    # Disaster intelligence
    "risk_cells",
    "flood_cells",
    "weather_observations",
    "resilience_scores",
    "hazard_observations",
    "hazard_sources",
    # Women's safety
    "trusted_circles",
    "trusted_circle_members",
    "ride_sessions",
    "checkin_sessions",
    "evidence_metadata",
    "evidence_audit_logs",
    # Infrastructure
    "push_subscriptions",
    "notification_jobs",
    "notification_attempts",
    "audit_logs",
    "background_jobs",
    "model_evaluations",
    "api_metrics",
}


def test_all_expected_tables_registered() -> None:
    actual_tables = set(Base.metadata.tables.keys())
    missing = EXPECTED_TABLES - actual_tables
    assert not missing, f"Missing tables in SQLAlchemy metadata: {sorted(missing)}"
    assert len(actual_tables) == len(EXPECTED_TABLES)


def test_geography_columns_use_srid_4326_and_spatial_index() -> None:
    geo_columns = []
    for table in Base.metadata.tables.values():
        for col in table.columns:
            if isinstance(col.type, Geography):
                geo_columns.append((table.name, col.name, col.type))
                assert col.type.srid == 4326, f"{table.name}.{col.name} must use SRID 4326"
                assert col.type.spatial_index is True, (
                    f"{table.name}.{col.name} must have spatial_index=True (GIST)"
                )
    assert len(geo_columns) >= 9


def test_all_timestamps_are_timezone_aware_utc() -> None:
    for table in Base.metadata.tables.values():
        for col in table.columns:
            if isinstance(col.type, DateTime):
                assert col.type.timezone is True, (
                    f"{table.name}.{col.name} must use DateTime(timezone=True)"
                )


def test_public_resources_use_uuid_primary_keys() -> None:
    non_uuid_pk_allowed = {
        "sos_locations",
        "sos_event_logs",
        "evidence_audit_logs",
        "notification_attempts",
        "audit_logs",
        "api_metrics",
    }
    for name, table in Base.metadata.tables.items():
        if name in non_uuid_pk_allowed:
            continue
        for pk_col in table.primary_key.columns:
            if pk_col.name == "role":
                continue
            assert isinstance(pk_col.type, UUID), f"{name}.{pk_col.name} should be UUID"


def test_sensitive_field_encryption_roundtrip() -> None:
    secret = "https://unifiedpush.example/UP-token-12345"
    encrypted = encrypt_sensitive(secret)
    assert encrypted != secret
    assert decrypt_sensitive(encrypted) == secret
