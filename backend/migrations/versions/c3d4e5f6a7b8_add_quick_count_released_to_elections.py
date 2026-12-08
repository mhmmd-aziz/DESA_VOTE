"""Add quick_count_released column to elections

Revision ID: c3d4e5f6a7b8
Revises: b2c3d4e5f6a7
Create Date: 2026-12-02 12:40:00.000000

"""
from typing import Sequence, Union

from alembic import context, op
import sqlalchemy as sa


revision: str = "c3d4e5f6a7b8"
down_revision: Union[str, Sequence[str], None] = "b2c3d4e5f6a7"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Tambahkan kolom quick_count_released pada tabel elections."""
    bind = op.get_bind()
    offline = context.is_offline_mode()
    inspector = None if offline else sa.inspect(bind)

    if offline:
        op.add_column(
            "elections",
            sa.Column("quick_count_released", sa.Boolean(), server_default=sa.false(), nullable=False),
        )
        return

    existing_cols = {c["name"] for c in inspector.get_columns("elections")}
    if "quick_count_released" not in existing_cols:
        op.add_column(
            "elections",
            sa.Column("quick_count_released", sa.Boolean(), server_default=sa.false(), nullable=False),
        )


def downgrade() -> None:
    bind = op.get_bind()
    offline = context.is_offline_mode()
    inspector = None if offline else sa.inspect(bind)

    if offline:
        op.drop_column("elections", "quick_count_released")
        return

    existing_cols = {c["name"] for c in inspector.get_columns("elections")}
    if "quick_count_released" in existing_cols:
        op.drop_column("elections", "quick_count_released")
