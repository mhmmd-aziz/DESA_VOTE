from sqlalchemy import Column, String, BigInteger, Enum, ForeignKey, DateTime, Integer, Text, UniqueConstraint
from sqlalchemy.dialects.mysql import LONGTEXT
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
import enum
from app.core.database import Base

class CandidateStatus(str, enum.Enum):
    active = "active"
    inactive = "inactive"

class Candidate(Base):
    __tablename__ = "candidates"

    id = Column(BigInteger, primary_key=True, index=True, autoincrement=True)
    election_id = Column(BigInteger, ForeignKey("elections.id"), nullable=False, index=True)
    candidate_number = Column(Integer, nullable=False)
    name = Column(String(150), nullable=False)
    photo = Column(Text().with_variant(LONGTEXT(), "mysql"), nullable=True)
    vision = Column(Text, nullable=True)
    mission = Column(Text, nullable=True)
    status = Column(Enum(CandidateStatus), default=CandidateStatus.active, nullable=False)
    
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    __table_args__ = (
        UniqueConstraint("election_id", "candidate_number", name="uq_election_candidate"),
    )

    election = relationship("Election", back_populates="candidates")
    votes = relationship("Vote", back_populates="candidate")
