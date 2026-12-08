from datetime import datetime, timezone, timedelta
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, BackgroundTasks, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from pydantic import BaseModel

from app.core.config import settings
from app.core.database import get_db
from app.models.audit import AuditLog
from app.models.blockchain import BlockchainTransaction, BlockchainTxStatus
from app.models.election import ElectionStatus
from app.models.candidate import CandidateStatus
from app.models.user import User as UserModel
from app.models.vote import Vote, VoteStatus
from app.models.voter import Voter, VoterStatus
from app.models.voter_participation import VoterParticipation
from app.schemas.vote import Vote as VoteSchema
from app.repositories import vote as crud_vote
from app.repositories import election as crud_election
from app.repositories import candidate as crud_candidate
from app.api.deps import get_current_user
from app.services.blockchain_service import (
    get_connected_contract,
    is_blockchain_configured,
    submit_vote_to_blockchain,
)
from app.utils.security import generate_vote_hash

router = APIRouter()


class VoteRequest(BaseModel):
    election_id: int
    candidate_id: int


def _naive_utc(value: datetime) -> datetime:
    """Normalisasi datetime dari MySQL (naive) maupun tz-aware ke UTC naive."""
    if value.tzinfo is not None:
        value = value.astimezone(timezone.utc).replace(tzinfo=None)
    return value.replace(microsecond=0)


@router.post("/", response_model=VoteSchema, status_code=status.HTTP_201_CREATED)
def cast_vote(
    vote_in: VoteRequest,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user),
):
    # 1. Lock baris voter agar dua request paralel tidak bisa sama-sama lolos.
    voter = (
        db.query(Voter)
        .filter(Voter.user_id == current_user.id)
        .with_for_update()
        .first()
    )
    if not voter:
        raise HTTPException(status_code=403, detail="Only registered voters can cast a vote")

    if voter.status == VoterStatus.blocked:
        raise HTTPException(status_code=403, detail="Akun pemilih Anda diblokir oleh panitia.")

    # 2. Wajah harus sudah terdaftar DAN diverifikasi baru-baru ini.
    if not voter.face_verified or not voter.face_embedding:
        raise HTTPException(
            status_code=403,
            detail="Biometrik wajah belum terdaftar. Silakan daftarkan wajah terlebih dahulu.",
        )

    now = _naive_utc(datetime.now(timezone.utc))
    if not voter.face_verified_at:
        raise HTTPException(
            status_code=403,
            detail="Verifikasi wajah diperlukan sebelum memilih. Silakan verifikasi wajah Anda.",
        )

    verified_at = _naive_utc(voter.face_verified_at)
    if now - verified_at > timedelta(minutes=settings.FACE_VERIFICATION_VALID_MINUTES):
        raise HTTPException(
            status_code=403,
            detail="Sesi verifikasi wajah sudah kedaluwarsa. Silakan verifikasi wajah ulang sebelum memilih.",
        )

    # 3. Election harus aktif DAN berada dalam rentang waktu yang sah.
    election = crud_election.get_election(db, election_id=vote_in.election_id)
    if not election:
        raise HTTPException(status_code=404, detail="Election not found")
    if election.status != ElectionStatus.active:
        raise HTTPException(status_code=400, detail="Election is not active")
    if now < _naive_utc(election.start_at) or now > _naive_utc(election.end_at):
        raise HTTPException(status_code=400, detail="Voting is outside the election period")

    # 4. Kandidat harus berasal dari election yang sama.
    candidate = crud_candidate.get_candidate(db, candidate_id=vote_in.candidate_id)
    if not candidate or candidate.election_id != vote_in.election_id:
        raise HTTPException(status_code=400, detail="Invalid candidate for this election")
    if candidate.status != CandidateStatus.active:
        raise HTTPException(
            status_code=400,
            detail="Kandidat ini sudah tidak aktif dan tidak dapat dipilih.",
        )

    # 5. Cek partisipasi pada tabel terpisah + UNIQUE(voter_id, election_id).
    existing_participation = crud_vote.get_participation_by_voter_and_election(
        db, voter_id=voter.id, election_id=election.id
    )
    if existing_participation:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="You have already voted in this election",
        )

    if settings.BLOCKCHAIN_REQUIRED:
        if not is_blockchain_configured():
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Layanan audit blockchain belum dikonfigurasi. Pencoblosan ditangguhkan sementara.",
            )
        _, bc_contract = get_connected_contract()
        if bc_contract is None:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Node blockchain sedang tidak dapat dihubungi. Pencoblosan memerlukan audit on-chain aktif.",
            )

    try:
        # 6a. Catat partisipasi (identitas pemilih HANYA tercatat di sini).
        # Potong ke bucket 5 menit agar timestamp tidak dapat dikorelasikan 1-to-1 ke votes.voted_at.
        participated_bucket = now.replace(minute=(now.minute // 5) * 5, second=0, microsecond=0)
        participation = VoterParticipation(
            election_id=election.id,
            voter_id=voter.id,
            participated_at=participated_bucket,
        )
        db.add(participation)
        db.flush()

        # 6b. Simpan surat suara ANONIM (tanpa voter_id) & hitung hash deterministik.
        new_vote = Vote(
            election_id=election.id,
            candidate_id=candidate.id,
            voted_at=now,
            vote_hash=f"pending:{uuid4().hex}",
            status=VoteStatus.confirmed,
        )
        db.add(new_vote)
        db.flush()

        new_vote.vote_hash = generate_vote_hash(
            vote_id=new_vote.id,
            election_id=new_vote.election_id,
            candidate_id=new_vote.candidate_id,
            voted_at=new_vote.voted_at,
        )

        # 7. Transaksi blockchain dibuat dalam transaksi DB yang sama.
        tx_record = BlockchainTransaction(
            vote_id=new_vote.id,
            network=settings.BLOCKCHAIN_NETWORK,
            contract_address=settings.BLOCKCHAIN_CONTRACT_ADDRESS,
            status=BlockchainTxStatus.pending,
        )
        db.add(tx_record)
        db.flush()

        # 8. Audit log hanya mencatat partisipasi (TIDAK mencantumkan vote_id agar rahasia terjaga).
        db.add(AuditLog(
            user_id=current_user.id,
            action="VOTE_CREATED",
            entity_type="VoterParticipation",
            entity_id=participation.id,
            metadata_info={"election_id": election.id},
        ))
        # Verifikasi wajah bersifat sekali pakai: setelah suara tercatat,
        # pemilih harus memverifikasi ulang untuk pemilihan berikutnya.
        voter.face_verified_at = None

        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Suara Anda sudah tercatat sebelumnya (duplicate vote terdeteksi).",
        )
    except Exception:
        db.rollback()
        raise

    db.refresh(new_vote)

    # 9. Kirim hash ke smart contract dan kembalikan status blockchain yang jujur ke klien.
    bc_status = submit_vote_to_blockchain(tx_record.id, new_vote.id, new_vote.vote_hash)
    refreshed_tx = (
        db.query(BlockchainTransaction)
        .filter(BlockchainTransaction.id == tx_record.id)
        .first()
    )

    vote_out = VoteSchema.model_validate(new_vote)
    vote_out.blockchain_status = bc_status or (
        refreshed_tx.status.value if refreshed_tx else "pending"
    )
    vote_out.transaction_hash = refreshed_tx.transaction_hash if refreshed_tx else None
    return vote_out


class MyVoteStatus(BaseModel):
    election_id: int
    has_voted: bool
    participation_id: int | None = None


@router.get("/me/status", response_model=MyVoteStatus)
def my_vote_status(
    election_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user),
):
    """Cek apakah pemilih yang sedang login sudah mencoblos pada election ini."""
    voter = db.query(Voter).filter(Voter.user_id == current_user.id).first()
    if not voter:
        raise HTTPException(status_code=403, detail="Only registered voters can vote")

    participation = crud_vote.get_participation_by_voter_and_election(
        db, voter_id=voter.id, election_id=election_id
    )
    return MyVoteStatus(
        election_id=election_id,
        has_voted=participation is not None,
        participation_id=participation.id if participation else None,
    )
