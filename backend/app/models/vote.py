from sqlalchemy import Column, String, BigInteger, Enum, ForeignKey, DateTime
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
import enum
from app.core.database import Base


class VoteStatus(str, enum.Enum):
    confirmed = "confirmed"


class Vote(Base):
    """Surat suara anonim (tidak menyimpan voter_id demi kerahasiaan pilihan)."""

    __tablename__ = "votes"

    id = Column(BigInteger, primary_key=True, index=True, autoincrement=True)
    election_id = Column(BigInteger, ForeignKey("elections.id"), nullable=False, index=True)
    candidate_id = Column(BigInteger, ForeignKey("candidates.id"), nullable=False, index=True)

    voted_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False, index=True)
    vote_hash = Column(String(64), unique=True, nullable=False, index=True)
    status = Column(Enum(VoteStatus), default=VoteStatus.confirmed, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    election = relationship("Election", back_populates="votes")
    candidate = relationship("Candidate", back_populates="votes")
    blockchain_transaction = relationship("BlockchainTransaction", back_populates="vote", uselist=False)
