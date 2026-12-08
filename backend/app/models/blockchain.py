from sqlalchemy import Column, String, BigInteger, Enum, ForeignKey, DateTime
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
import enum
from app.core.database import Base

class BlockchainTxStatus(str, enum.Enum):
    pending = "pending"
    confirmed = "confirmed"
    failed = "failed"

class BlockchainTransaction(Base):
    __tablename__ = "blockchain_transactions"

    id = Column(BigInteger, primary_key=True, index=True, autoincrement=True)
    vote_id = Column(BigInteger, ForeignKey("votes.id"), unique=True, nullable=False, index=True)
    transaction_hash = Column(String(255), unique=True, nullable=True, index=True)
    block_number = Column(BigInteger, nullable=True)
    network = Column(String(100), nullable=False)
    contract_address = Column(String(255), nullable=True)
    status = Column(Enum(BlockchainTxStatus), default=BlockchainTxStatus.pending, nullable=False, index=True)
    
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    confirmed_at = Column(DateTime(timezone=True), nullable=True)

    vote = relationship("Vote", back_populates="blockchain_transaction")
