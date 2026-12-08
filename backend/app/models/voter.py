from sqlalchemy import Column, String, BigInteger, Enum, ForeignKey, DateTime, Boolean, Text
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
import enum
from app.core.database import Base

class VoterStatus(str, enum.Enum):
    pending = "pending"
    active = "active"
    verified = "verified"
    blocked = "blocked"

class Voter(Base):
    __tablename__ = "voters"

    id = Column(BigInteger, primary_key=True, index=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), unique=True, nullable=True, index=True)
    nik = Column(String(20), unique=True, nullable=False, index=True)
    full_name = Column(String(150), nullable=False)
    face_embedding = Column(Text, nullable=True) # Will be registered by voter themselves from mobile app
    face_verified = Column(Boolean, default=False, nullable=False)
    # Kapan verifikasi wajah terakhir berhasil. Dipakai backend untuk memastikan
    # pemilih benar-benar memverifikasi wajah tepat sebelum mencoblos.
    face_verified_at = Column(DateTime(timezone=True), nullable=True)
    has_voted = Column(Boolean, default=False, nullable=False)
    status = Column(Enum(VoterStatus), default=VoterStatus.pending, nullable=False, index=True)
    
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    user = relationship("User", back_populates="voter")
    participations = relationship("VoterParticipation", back_populates="voter")
