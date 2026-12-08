"""Widen candidate.photo to LONGTEXT and decouple votes from voter_id

Revision ID: b2c3d4e5f6a7
Revises: a1b2c3d4e5f6
Create Date: 2026-11-19 00:00:00.000000

"""
from typing import Sequence, Union

from alembic import context, op
import sqlalchemy as sa
from sqlalchemy.dialects import mysql


revision: str = "b2c3d4e5f6a7"
down_revision: Union[str, Sequence[str], None] = "a1b2c3d4e5f6"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Perbesar kolom foto kandidat dan pisahkan identitas pemilih dari tabel votes."""
    bind = op.get_bind()
    offline = context.is_offline_mode()
    inspector = None if offline else sa.inspect(bind)

    # 1. Perbesar candidates.photo agar dapat menampung pas foto base64 hingga 5 MB.
    if bind.dialect.name == "mysql":
        op.alter_column(
            "candidates",
            "photo",
            existing_type=sa.Text(),
            type_=mysql.LONGTEXT(),
            existing_nullable=True,
        )

    # 2. Buat tabel voter_participations jika belum ada.
    if offline or not inspector.has_table("voter_participations"):
        op.create_table(
            "voter_participations",
            sa.Column("id", sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column("election_id", sa.BigInteger(), nullable=False),
            sa.Column("voter_id", sa.BigInteger(), nullable=False),
            sa.Column(
                "participated_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
            sa.ForeignKeyConstraint(["election_id"], ["elections.id"]),
            sa.ForeignKeyConstraint(["voter_id"], ["voters.id"]),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("voter_id", "election_id", name="uq_voter_participation"),
        )
        op.create_index(
            op.f("ix_voter_participations_id"),
            "voter_participations",
            ["id"],
            unique=False,
        )
        op.create_index(
            op.f("ix_voter_participations_election_id"),
            "voter_participations",
            ["election_id"],
            unique=False,
        )
        op.create_index(
            op.f("ix_voter_participations_voter_id"),
            "voter_participations",
            ["voter_id"],
            unique=False,
        )
        op.create_index(
            op.f("ix_voter_participations_participated_at"),
            "voter_participations",
            ["participated_at"],
            unique=False,
        )

    # 3. Pindahkan data partisipasi yang sudah ada lalu hapus voter_id dari tabel votes.
    vote_columns = {"voter_id"} if offline else {col["name"] for col in inspector.get_columns("votes")}
    if "voter_id" in vote_columns:
        op.execute(
            sa.text(
                "INSERT INTO voter_participations (election_id, voter_id, participated_at) "
                "SELECT election_id, voter_id, voted_at FROM votes v "
                "WHERE v.voter_id IS NOT NULL "
                "AND NOT EXISTS ("
                "  SELECT 1 FROM voter_participations vp "
                "  WHERE vp.election_id = v.election_id AND vp.voter_id = v.voter_id"
                ")"
            )
        )

        if bind.dialect.name == "sqlite" and not offline:
            with op.batch_alter_table("votes", recreate="always") as batch_op:
                batch_op.drop_column("voter_id")
        elif offline:
            op.drop_constraint("uq_voter_election", "votes", type_="unique")
            op.drop_index(op.f("ix_votes_voter_id"), table_name="votes")
            op.drop_column("votes", "voter_id")
        else:
            # Re-inspect di tiap tahap karena di MySQL drop unique/FK juga menghapus index terkait.
            for fk in sa.inspect(bind).get_foreign_keys("votes"):
                if "voter_id" in (fk.get("constrained_columns") or []) and fk.get("name"):
                    op.drop_constraint(fk["name"], "votes", type_="foreignkey")

            for uq in sa.inspect(bind).get_unique_constraints("votes"):
                if "voter_id" in (uq.get("column_names") or []) and uq.get("name"):
                    op.drop_constraint(uq["name"], "votes", type_="unique")

            for idx in sa.inspect(bind).get_indexes("votes"):
                if "voter_id" in (idx.get("column_names") or []) and idx.get("name"):
                    op.drop_index(idx["name"], table_name="votes")

            op.drop_column("votes", "voter_id")


def downgrade() -> None:
    """Kembalikan skema sebelumnya (catatan: relasi voter_id pada suara lama tetap anonim)."""
    bind = op.get_bind()
    offline = context.is_offline_mode()
    inspector = None if offline else sa.inspect(bind)
    vote_columns = set() if offline else {col["name"] for col in inspector.get_columns("votes")}

    if "voter_id" not in vote_columns:
        op.add_column("votes", sa.Column("voter_id", sa.BigInteger(), nullable=True))
        op.create_foreign_key(None, "votes", "voters", ["voter_id"], ["id"])
        op.create_index(op.f("ix_votes_voter_id"), "votes", ["voter_id"], unique=False)
        op.create_unique_constraint("uq_voter_election", "votes", ["voter_id", "election_id"])

    if offline or inspector.has_table("voter_participations"):
        op.drop_table("voter_participations")

    if bind.dialect.name == "mysql":
        op.alter_column(
            "candidates",
            "photo",
            existing_type=mysql.LONGTEXT(),
            type_=sa.Text(),
            existing_nullable=True,
        )
