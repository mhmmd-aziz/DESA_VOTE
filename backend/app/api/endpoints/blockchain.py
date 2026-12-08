from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.models.blockchain import BlockchainTransaction, BlockchainTxStatus
from app.models.vote import Vote
from app.models.user import User as UserModel
from app.api.deps import get_current_admin
from app.services.blockchain_service import (
    get_connected_contract,
    get_on_chain_stored_vote_ids,
    is_blockchain_configured,
    resync_missing_on_chain_votes,
    retry_pending_blockchain_transactions,
    verify_vote_on_chain,
)
from app.utils.security import generate_vote_hash

router = APIRouter()


class BlockchainVerificationResult(BaseModel):
    vote_id: int
    election_id: int
    db_hash: str
    recomputed_hash: str
    hash_valid: bool
    tx_status: str
    tx_hash: Optional[str] = None
    block_number: Optional[int] = None
    on_chain_valid: Optional[bool] = None
    is_valid: bool
    status: str


class BlockchainAuditSummary(BaseModel):
    configured: bool
    chain_connected: bool
    total_db_votes: int
    valid_count: int
    offchain_only_count: int = 0
    invalid_count: int
    pending_or_failed_count: int
    on_chain_total_events: Optional[int] = None
    missing_from_db_vote_ids: List[int] = []
    results: List[BlockchainVerificationResult]


def _run_verification(db: Session, election_id: Optional[int] = None):
    query = db.query(Vote)
    if election_id is not None:
        query = query.filter(Vote.election_id == election_id)
    votes = query.order_by(Vote.id.asc()).all()

    tx_map = {
        tx.vote_id: tx
        for tx in db.query(BlockchainTransaction).all()
    }

    _, contract = get_connected_contract()
    chain_connected = contract is not None

    results: List[BlockchainVerificationResult] = []
    db_vote_ids = set()

    for vote in votes:
        db_vote_ids.add(vote.id)
        tx = tx_map.get(vote.id)

        recomputed_hash = generate_vote_hash(
            vote_id=vote.id,
            election_id=vote.election_id,
            candidate_id=vote.candidate_id,
            voted_at=vote.voted_at,
        )
        hash_valid = recomputed_hash == vote.vote_hash
        tx_status = tx.status.value if tx else "missing"

        on_chain_valid: Optional[bool] = None
        if tx and tx.status == BlockchainTxStatus.confirmed and hash_valid and contract is not None:
            on_chain_valid = verify_vote_on_chain(vote.id, vote.vote_hash, contract=contract)

        if not tx:
            status_label = "missing_transaction"
            is_valid = False
        elif not hash_valid:
            status_label = "hash_mismatch"
            is_valid = False
        elif tx.status != BlockchainTxStatus.confirmed:
            status_label = f"transaction_{tx_status}"
            is_valid = False
        elif on_chain_valid is False:
            status_label = "on_chain_mismatch"
            is_valid = False
        elif on_chain_valid is None:
            status_label = "unverified_offchain_only"
            is_valid = False
        else:
            status_label = "valid"
            is_valid = True

        results.append(
            BlockchainVerificationResult(
                vote_id=vote.id,
                election_id=vote.election_id,
                db_hash=vote.vote_hash,
                recomputed_hash=recomputed_hash,
                hash_valid=hash_valid,
                tx_status=tx_status,
                tx_hash=tx.transaction_hash if tx else None,
                block_number=tx.block_number if tx else None,
                on_chain_valid=on_chain_valid,
                is_valid=is_valid,
                status=status_label,
            )
        )

    on_chain_ids = get_on_chain_stored_vote_ids(contract=contract) if contract is not None else None
    missing_from_db: List[int] = []
    if on_chain_ids is not None and election_id is None:
        all_db_vote_ids = {row[0] for row in db.query(Vote.id).all()}
        missing_from_db = sorted(on_chain_ids - all_db_vote_ids)

    return {
        "configured": is_blockchain_configured(),
        "chain_connected": chain_connected,
        "on_chain_total_events": len(on_chain_ids) if on_chain_ids is not None else None,
        "missing_from_db_vote_ids": missing_from_db,
        "results": results,
    }


@router.post("/verify", response_model=List[BlockchainVerificationResult])
def verify_blockchain_integrity(
    election_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Verifikasi integritas vote terhadap hash DB dan smart contract (pakai 1 koneksi RPC)."""
    data = _run_verification(db, election_id=election_id)
    return data["results"]


@router.get("/audit-summary", response_model=BlockchainAuditSummary)
def get_blockchain_audit_summary(
    election_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Ringkasan audit lengkap termasuk deteksi suara on-chain yang hilang di DB."""
    data = _run_verification(db, election_id=election_id)
    results = data["results"]
    valid_count = sum(1 for r in results if r.is_valid)
    offchain_only_count = sum(1 for r in results if r.status == "unverified_offchain_only")
    pending_or_failed = sum(
        1 for r in results if r.status.startswith("transaction_") or r.status == "missing_transaction"
    )
    invalid_strict_count = (
        len(results) - valid_count - offchain_only_count + len(data["missing_from_db_vote_ids"])
    )

    return BlockchainAuditSummary(
        configured=data["configured"],
        chain_connected=data["chain_connected"],
        total_db_votes=len(results),
        valid_count=valid_count,
        offchain_only_count=offchain_only_count,
        invalid_count=invalid_strict_count,
        pending_or_failed_count=pending_or_failed,
        on_chain_total_events=data["on_chain_total_events"],
        missing_from_db_vote_ids=data["missing_from_db_vote_ids"],
        results=results,
    )


class BlockchainRetryResult(BaseModel):
    attempted: int
    pending: int
    failed: int
    confirmed: int


@router.post("/retry", response_model=BlockchainRetryResult)
def retry_blockchain_transactions(
    limit: int = 100,
    current_user: UserModel = Depends(get_current_admin),
):
    """Kirim ulang transaksi blockchain yang masih pending/gagal."""
    summary = retry_pending_blockchain_transactions(limit=max(1, min(limit, 500)))
    return BlockchainRetryResult(**summary)


class BlockchainResyncResult(BaseModel):
    attempted: int
    confirmed: int
    pending: int
    failed: int
    skipped_tampered: int
    skipped_conflict: int


@router.post("/resync", response_model=BlockchainResyncResult)
def resync_blockchain_transactions(
    election_id: Optional[int] = Query(None),
    limit: int = 200,
    current_user: UserModel = Depends(get_current_admin),
):
    """Sinkronkan ulang hash suara valid yang belum ada di smart contract (mis. pasca restart Hardhat)."""
    try:
        summary = resync_missing_on_chain_votes(
            election_id=election_id,
            limit=max(1, min(limit, 500)),
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    return BlockchainResyncResult(**summary)
