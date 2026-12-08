from sqlalchemy import Column, String, BigInteger, Enum, DateTime, Text, Boolean
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
import enum
from app.core.database import Base

class ElectionStatus(str, enum.Enum):
    draft = "draft"
    scheduled = "scheduled"
    active = "active"
    completed = "completed"
    cancelled = "cancelled"

class Election(Base):
    __tablename__ = "elections"

    id = Column(BigInteger, primary_key=True, index=True, autoincrement=True)
    name = Column(String(150), nullable=False)
    description = Column(Text, nullable=True)
    start_at = Column(DateTime(timezone=True), nullable=False, index=True)
    end_at = Column(DateTime(timezone=True), nullable=False, index=True)
    status = Column(Enum(ElectionStatus), default=ElectionStatus.draft, nullable=False, index=True)
    quick_count_released = Column(Boolean, default=False, server_default="0", nullable=False)
    
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    candidates = relationship("Candidate", back_populates="election")
    votes = relationship("Vote", back_populates="election")
    participations = relationship("VoterParticipation", back_populates="election")
