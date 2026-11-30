"""Initial Pashe Achi 2.0 PostgreSQL + PostGIS schema.

Revision ID: 0001_initial_schema
Revises:
Create Date: 2026-11-27 15:00:00+00:00

"""
from typing import Sequence, Union

from alembic import op
from app.db.base import Base
import app.db.models  # noqa: F401

revision: str = "0001_initial_schema"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.execute("CREATE EXTENSION IF NOT EXISTS pgcrypto;")
    op.execute("CREATE EXTENSION IF NOT EXISTS postgis;")
    bind = op.get_bind()
    Base.metadata.create_all(bind=bind)


def downgrade() -> None:
    bind = op.get_bind()
    Base.metadata.drop_all(bind=bind)
