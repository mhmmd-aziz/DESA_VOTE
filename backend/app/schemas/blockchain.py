from pydantic import BaseModel, ConfigDict
from datetime import datetime
from typing import Optional
from app.models.blockchain import BlockchainTxStatus

class BlockchainTxBase(BaseModel):
    vote_id: int
    network: str
    contract_address: Optional[str] = None
    status: BlockchainTxStatus = BlockchainTxStatus.pending

class BlockchainTxCreate(BlockchainTxBase):
    transaction_hash: Optional[str] = None

class BlockchainTx(BlockchainTxBase):
    id: int
    transaction_hash: Optional[str] = None
    block_number: Optional[int] = None
    created_at: datetime
    confirmed_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)
