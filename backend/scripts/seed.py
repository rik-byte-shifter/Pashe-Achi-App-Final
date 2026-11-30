"""Development seed script for Pashe Achi 2.0 PostgreSQL database."""
import asyncio
import hashlib
import uuid
from datetime import datetime, timedelta, timezone

from argon2 import PasswordHasher
from sqlalchemy import select

from app.core.security import encrypt_sensitive
from app.db.models import (
    DangerAlert,
    EmergencyContact,
    HazardSource,
    ResilienceScore,
    SosEvent,
    SosLocation,
    User,
    UserCredential,
    UserPreference,
    UserRole,
)
from app.db.session import AsyncSessionLocal, transaction_scope

ph = PasswordHasher()


async def seed() -> None:
    async with AsyncSessionLocal() as session:
        async with transaction_scope(session):
            existing = await session.scalar(
                select(User).where(User.email == "demo.citizen@pasheachi.local")
            )
            if existing:
                print("Seed data already present; skipping.")
                return

            citizen_id = uuid.uuid4()
            admin_id = uuid.uuid4()

            citizen = User(
                id=citizen_id,
                email="demo.citizen@pasheachi.local",
                phone="+8801700000001",
                phone_hash=hashlib.sha256(b"8801700000001").hexdigest(),
                display_name="Demo Citizen",
                preferred_language="bn",
                email_verified=True,
            )
            admin = User(
                id=admin_id,
                email="admin@pasheachi.local",
                display_name="Demo Moderator",
                preferred_language="en",
                email_verified=True,
            )
            session.add_all([citizen, admin])
            await session.flush()

            session.add_all([
                UserCredential(user_id=citizen_id, password_hash=ph.hash("DemoCitizen123!")),
                UserCredential(user_id=admin_id, password_hash=ph.hash("DemoAdmin123!")),
                UserRole(user_id=citizen_id, role="user"),
                UserRole(user_id=admin_id, role="admin"),
                UserPreference(user_id=citizen_id, locale="bn", ai_consent=True),
                EmergencyContact(
                    user_id=citizen_id,
                    contact_name="Trusted Family",
                    phone_encrypted=encrypt_sensitive("+8801700000099"),
                    phone_hash=hashlib.sha256(b"8801700000099").hexdigest(),
                    relationship="Family",
                    priority=1,
                ),
            ])

            sos_id = uuid.uuid4()
            now = datetime.now(timezone.utc)
            session.add(
                SosEvent(
                    id=sos_id,
                    user_id=citizen_id,
                    event_type="manual",
                    status="resolved",
                    location="SRID=4326;POINT(90.4125 23.8103)",
                    location_accuracy_m=12.0,
                    location_captured_at=now - timedelta(hours=1),
                    description="Seeded resolved SOS test event in Dhaka.",
                    resolved_at=now - timedelta(minutes=45),
                )
            )
            await session.flush()

            session.add(
                SosLocation(
                    sos_event_id=sos_id,
                    location="SRID=4326;POINT(90.4125 23.8103)",
                    accuracy_meters=12.0,
                    captured_at=now - timedelta(hours=1),
                )
            )

            session.add(
                DangerAlert(
                    reporter_id=citizen_id,
                    alert_type="Waterlogging",
                    title="Knee-deep waterlogging near Mirpur 10",
                    description="Seeded development alert for local testing.",
                    location="SRID=4326;POINT(90.3687 23.8069)",
                    location_name="Mirpur 10, Dhaka",
                    severity=3,
                    water_depth_level=2,
                    status="active",
                )
            )

            source = HazardSource(
                name="Open-Meteo",
                source_type="weather_api",
                base_url="https://api.open-meteo.com",
            )
            session.add(source)
            session.add(
                ResilienceScore(
                    division="dhaka",
                    score=64.5,
                    band="Moderate",
                    components_json={"flood": 58, "heat": 70, "air": 72, "storm": 20},
                )
            )

        print("Seeded Pashe Achi 2.0 development data successfully.")


if __name__ == "__main__":
    asyncio.run(seed())
