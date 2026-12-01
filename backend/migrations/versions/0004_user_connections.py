"""Add user_connections table for user-to-user connections.

Revision ID: 0004_user_connections
Revises: 0003_user_reports
Create Date: 2026-12-01 00:22:00+00:00
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0004_user_connections"
down_revision: Union[str, None] = "0003_user_reports"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    if sa.inspect(bind).has_table("user_connections"):
        return
    op.create_table(
        "user_connections",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("requester_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("addressee_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('pending', 'accepted', 'declined')",
            name="user_connections_status_valid",
        ),
        sa.CheckConstraint("requester_id <> addressee_id", name="user_connections_no_self"),
        sa.ForeignKeyConstraint(["requester_id"], ["users.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["addressee_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("requester_id", "addressee_id", name="uq_user_connection_pair"),
    )
    op.create_index("idx_user_connections_requester", "user_connections", ["requester_id", "status"], unique=False)
    op.create_index("idx_user_connections_addressee", "user_connections", ["addressee_id", "status"], unique=False)


def downgrade() -> None:
    op.drop_index("idx_user_connections_addressee", table_name="user_connections")
    op.drop_index("idx_user_connections_requester", table_name="user_connections")
    op.drop_table("user_connections")
