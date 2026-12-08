from sqlalchemy import Column, BigInteger, ForeignKey, DateTime, UniqueConstraint
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.core.database import Base


class VoterParticipation(Base):
    """Catatan partisipasi pemilih per pemilihan (tanpa pilihan kandidat).

    Memisahkan identitas pemilih dengan tabel ``votes`` agar asas rahasia
    (Privacy by Design) terjaga sekaligus mencegah suara ganda per sesi.
    """

    __tablename__ = "voter_participations"

    id = Column(BigInteger, primary_key=True, index=True, autoincrement=True)
    election_id = Column(BigInteger, ForeignKey("elections.id"), nullable=False, index=True)
    voter_id = Column(BigInteger, ForeignKey("voters.id"), nullable=False, index=True)
    participated_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False, index=True)

    __table_args__ = (
        UniqueConstraint("voter_id", "election_id", name="uq_voter_participation"),
    )

    election = relationship("Election", back_populates="participations")
    voter = relationship("Voter", back_populates="participations")
