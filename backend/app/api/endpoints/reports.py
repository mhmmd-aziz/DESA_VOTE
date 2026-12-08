from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from pydantic import BaseModel

from app.core.config import settings
from app.core.database import get_db
from app.models.voter import Voter
from app.models.vote import Vote
from app.models.candidate import Candidate, CandidateStatus
from app.models.election import Election, ElectionStatus
from app.models.blockchain import BlockchainTransaction, BlockchainTxStatus
from app.api.deps import get_current_admin
from app.models.user import User as UserModel

router = APIRouter()


class CandidateTally(BaseModel):
    candidate_id: int
    candidate_number: int
    name: str
    photo: Optional[str] = None
    vision: Optional[str] = None
    status: str
    vote_count: int
    percentage: float


class DashboardReport(BaseModel):
    election_id: Optional[int] = None
    election_name: Optional[str] = None
    election_status: Optional[str] = None
    quick_count_released: bool = False
    total_voters: int
    verified_voters: int
    total_voted: int
    total_not_voted: int = 0
    vote_gap: int = 0
    participation_rate: float
    total_candidates: int
    blockchain_txs: int
    blockchain_confirmed: int
    blockchain_pending: int
    blockchain_failed: int
    results: List[CandidateTally] = []


class PublicElectionResults(BaseModel):
    election_id: Optional[int] = None
    election_name: Optional[str] = None
    election_status: Optional[str] = None
    quick_count_released: bool = False
    results_visible: bool = True
    message: Optional[str] = None
    total_voters: Optional[int] = None
    total_voted: int
    total_not_voted: Optional[int] = None
    participation_rate: float
    blockchain_confirmed: int
    results: List[CandidateTally] = []


def _resolve_election(db: Session, election_id: Optional[int]) -> Optional[Election]:
    if election_id is not None:
        election = db.query(Election).filter(Election.id == election_id).first()
        if not election:
            raise HTTPException(status_code=404, detail="Sesi pemilihan tidak ditemukan.")
        return election
    active = (
        db.query(Election)
        .filter(Election.status == ElectionStatus.active)
        .order_by(Election.id.desc())
        .first()
    )
    if active:
        return active
    return db.query(Election).order_by(Election.id.desc()).first()


def _compute_candidate_tallies(db: Session, election_id: Optional[int]) -> tuple[List[CandidateTally], int]:
    if election_id is None:
        return [], 0

    candidates = (
        db.query(Candidate)
        .filter(Candidate.election_id == election_id)
        .order_by(Candidate.candidate_number.asc(), Candidate.id.asc())
        .all()
    )
    counts_rows = (
        db.query(Vote.candidate_id, func.count(Vote.id))
        .filter(Vote.election_id == election_id)
        .group_by(Vote.candidate_id)
        .all()
    )
    counts_map = {cand_id: int(cnt) for cand_id, cnt in counts_rows}
    total_votes = sum(counts_map.values())

    tallies: List[CandidateTally] = []
    for cand in candidates:
        cnt = counts_map.get(cand.id, 0)
        pct = round((cnt / total_votes) * 100, 2) if total_votes > 0 else 0.0
        tallies.append(
            CandidateTally(
                candidate_id=cand.id,
                candidate_number=cand.candidate_number,
                name=cand.name,
                photo=cand.photo,
                vision=cand.vision,
                status=cand.status.value if hasattr(cand.status, "value") else str(cand.status),
                vote_count=cnt,
                percentage=pct,
            )
        )
    return tallies, total_votes


@router.get("/dashboard", response_model=DashboardReport)
def get_dashboard_stats(
    election_id: Optional[int] = Query(None, description="ID sesi pemilihan (opsional)"),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    election = _resolve_election(db, election_id)
    target_election_id = election.id if election else None

    total_voters = db.query(func.count(Voter.id)).scalar() or 0
    verified_voters = (
        db.query(func.count(Voter.id)).filter(Voter.face_verified == True).scalar() or 0  # noqa: E712
    )

    if target_election_id is not None:
        total_voted = (
            db.query(func.count(Vote.id))
            .filter(Vote.election_id == target_election_id)
            .scalar()
            or 0
        )
        total_candidates = (
            db.query(func.count(Candidate.id))
            .filter(Candidate.election_id == target_election_id)
            .scalar()
            or 0
        )
        tx_base = (
            db.query(BlockchainTransaction)
            .join(Vote, BlockchainTransaction.vote_id == Vote.id)
            .filter(Vote.election_id == target_election_id)
        )
        blockchain_txs = tx_base.count()
        blockchain_confirmed = tx_base.filter(
            BlockchainTransaction.status == BlockchainTxStatus.confirmed
        ).count()
        blockchain_pending = tx_base.filter(
            BlockchainTransaction.status == BlockchainTxStatus.pending
        ).count()
        blockchain_failed = tx_base.filter(
            BlockchainTransaction.status == BlockchainTxStatus.failed
        ).count()
    else:
        total_voted = 0
        total_candidates = 0
        blockchain_txs = 0
        blockchain_confirmed = 0
        blockchain_pending = 0
        blockchain_failed = 0

    participation = min(100.0, round((total_voted / total_voters) * 100, 2)) if total_voters else 0.0
    total_not_voted = max(0, total_voters - total_voted)
    vote_gap = total_not_voted - total_voted
    tallies, _ = _compute_candidate_tallies(db, target_election_id)

    return DashboardReport(
        election_id=target_election_id,
        election_name=election.name if election else None,
        election_status=(
            election.status.value if election and hasattr(election.status, "value") else (str(election.status) if election else None)
        ),
        quick_count_released=bool(election.quick_count_released) if election else False,
        total_voters=total_voters,
        verified_voters=verified_voters,
        total_voted=total_voted,
        total_not_voted=total_not_voted,
        vote_gap=vote_gap,
        participation_rate=participation,
        total_candidates=total_candidates,
        blockchain_txs=blockchain_txs,
        blockchain_confirmed=blockchain_confirmed,
        blockchain_pending=blockchain_pending,
        blockchain_failed=blockchain_failed,
        results=tallies,
    )


@router.get("/public-results", response_model=PublicElectionResults)
def get_public_results(
    election_id: Optional[int] = Query(None, description="ID sesi pemilihan (opsional)"),
    db: Session = Depends(get_db),
):
    """Endpoint publik (tanpa data pribadi pemilih) untuk fitur Hitung Cepat di Mobile."""
    if election_id is not None:
        election = _resolve_election(db, election_id)
        if election and election.status not in (ElectionStatus.active, ElectionStatus.completed):
            election = None
    else:
        # Prioritaskan sesi yang quick count-nya sudah dirilis resmi oleh admin.
        election = (
            db.query(Election)
            .filter(
                Election.status.in_([ElectionStatus.active, ElectionStatus.completed]),
                Election.quick_count_released == True,  # noqa: E712
            )
            .order_by(Election.id.desc())
            .first()
        )
        if not election:
            election = (
                db.query(Election)
                .filter(Election.status.in_([ElectionStatus.active, ElectionStatus.completed]))
                .order_by(Election.id.desc())
                .first()
            )

    if not election:
        return PublicElectionResults(
            quick_count_released=False,
            results_visible=False,
            message="Belum ada sesi pemilihan yang sedang berlangsung atau selesai.",
            total_voters=None,
            total_voted=0,
            total_not_voted=None,
            participation_rate=0.0,
            blockchain_confirmed=0,
            results=[],
        )

    election_status = election.status.value if hasattr(election.status, "value") else str(election.status)
    released = bool(getattr(election, "quick_count_released", False))
    can_show_results = released or settings.PUBLIC_LIVE_RESULTS or (election.status == ElectionStatus.completed)

    if not can_show_results:
        return PublicElectionResults(
            election_id=election.id,
            election_name=election.name,
            election_status=election_status,
            quick_count_released=False,
            results_visible=False,
            message=(
                "Perolehan suara sementara ditutup selama pemungutan berlangsung. "
                "Hasil akan tampil begitu panitia merilis Quick Count atau setelah pemilihan SELESAI."
            ),
            total_voters=None,
            total_voted=0,
            total_not_voted=None,
            participation_rate=0.0,
            blockchain_confirmed=0,
            results=[],
        )

    total_voters = db.query(func.count(Voter.id)).scalar() or 0
    tallies, total_voted = _compute_candidate_tallies(db, election.id)
    total_not_voted = max(0, total_voters - total_voted)
    active_tallies = [t for t in tallies if t.status == CandidateStatus.active.value or t.vote_count > 0]
    blockchain_confirmed = (
        db.query(func.count(BlockchainTransaction.id))
        .join(Vote, BlockchainTransaction.vote_id == Vote.id)
        .filter(
            Vote.election_id == election.id,
            BlockchainTransaction.status == BlockchainTxStatus.confirmed,
        )
        .scalar()
        or 0
    )
    participation = min(100.0, round((total_voted / total_voters) * 100, 2)) if total_voters else 0.0

    return PublicElectionResults(
        election_id=election.id,
        election_name=election.name,
        election_status=election_status,
        quick_count_released=released,
        results_visible=True,
        message=None,
        total_voters=total_voters,
        total_voted=total_voted,
        total_not_voted=total_not_voted,
        participation_rate=participation,
        blockchain_confirmed=blockchain_confirmed,
        results=active_tallies,
    )
