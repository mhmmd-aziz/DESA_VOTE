"""Add face_verified_at and align voter/candidate columns

Menyesuaikan skema database dengan model terbaru:
- voters.user_id dan voters.face_embedding boleh NULL (pemilih DPT belum punya akun).
- voters.face_verified_at menyimpan waktu verifikasi wajah terakhir.
- candidates.photo menjadi TEXT agar dapat menyimpan foto base64.

Revision ID: a1b2c3d4e5f6
Revises: 0d7dc5d574e3
Create Date: 2026-11-07 00:00:00.000000

"""
from typing import Sequence, Union

from alembic import context, op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = "a1b2c3d4e5f6"
down_revision: Union[str, Sequence[str], None] = "0d7dc5d574e3"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.alter_column(
        "voters",
        "user_id",
        existing_type=sa.BigInteger(),
        nullable=True,
    )
    op.alter_column(
        "voters",
        "face_embedding",
        existing_type=sa.Text(),
        nullable=True,
    )
    op.add_column(
        "voters",
        sa.Column("face_verified_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.alter_column(
        "candidates",
        "photo",
        existing_type=sa.String(length=255),
        type_=sa.Text(),
        existing_nullable=True,
    )


def downgrade() -> None:
    """Downgrade schema dengan aman tanpa merusak data DPT atau foto kandidat yang sudah ada."""
    bind = op.get_bind()
    offline = context.is_offline_mode()

    can_shrink_photo = True
    has_null_face = False
    has_null_user = False
    if not offline:
        max_photo_len = bind.execute(sa.text("SELECT COALESCE(MAX(LENGTH(photo)), 0) FROM candidates")).scalar() or 0
        can_shrink_photo = int(max_photo_len) <= 255
        has_null_face = (
            bind.execute(sa.text("SELECT COUNT(*) FROM voters WHERE face_embedding IS NULL")).scalar() or 0
        ) > 0
        has_null_user = (
            bind.execute(sa.text("SELECT COUNT(*) FROM voters WHERE user_id IS NULL")).scalar() or 0
        ) > 0

    if can_shrink_photo:
        op.alter_column(
            "candidates",
            "photo",
            existing_type=sa.Text(),
            type_=sa.String(length=255),
            existing_nullable=True,
        )

    op.drop_column("voters", "face_verified_at")

    if not has_null_face:
        op.alter_column(
            "voters",
            "face_embedding",
            existing_type=sa.Text(),
            nullable=False,
        )
    if not has_null_user:
        op.alter_column(
            "voters",
            "user_id",
            existing_type=sa.BigInteger(),
            nullable=False,
        )
