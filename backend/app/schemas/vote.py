from datetime import datetime
from typing import Optional
from pydantic import BaseModel, ConfigDict
from app.models.vote import VoteStatus


class VoteBase(BaseModel):
    election_id: int
    candidate_id: int


class VoteCreate(VoteBase):
    vote_hash: str
    voted_at: Optional[datetime] = None


class Vote(VoteBase):
    id: int
    voted_at: datetime
    vote_hash: str
    status: VoteStatus
    created_at: datetime
    blockchain_status: Optional[str] = None
    transaction_hash: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)
