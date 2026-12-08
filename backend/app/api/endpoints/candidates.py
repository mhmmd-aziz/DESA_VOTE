from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from app.core.config import settings
from app.core.database import get_db
from app.models.candidate import Candidate as CandidateModel, CandidateStatus
from app.models.election import Election as ElectionModel, ElectionStatus
from app.schemas.candidate import Candidate, CandidateCreate, CandidateUpdate, CandidatePublicDetail, CandidateSelfUpdate
from app.repositories import candidate as crud_candidate
from app.api.deps import get_current_user, get_current_admin
from app.models.user import User as UserModel
from app.models.vote import Vote
from app.schemas.audit import AuditLogCreate
from app.repositories import audit as crud_audit
from app.utils.security import create_candidate_link_token, verify_candidate_link_token

router = APIRouter()


def _require_candidate_token(candidate_id: int, token: str) -> None:
    if not verify_candidate_link_token(candidate_id, token):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Link kandidat tidak valid atau sudah kedaluwarsa."
        )


def _election_has_votes(db: Session, election_id: int) -> bool:
    return db.query(Vote.id).filter(Vote.election_id == election_id).first() is not None


@router.get("/public/{candidate_id}", response_model=CandidatePublicDetail)
def get_candidate_public(
    candidate_id: int,
    token: str = Query(..., description="Token unik dari link kandidat"),
    db: Session = Depends(get_db)
):
    """
    Public endpoint: Allows a specific candidate to view their assigned slot details
    via their unique shared link (token HMAC, bukan ID yang bisa ditebak).
    """
    _require_candidate_token(candidate_id, token)
    candidate = crud_candidate.get_candidate(db, candidate_id=candidate_id)
    if not candidate:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Data kandidat tidak ditemukan atau link sudah tidak berlaku."
        )

    election_name = candidate.election.name if candidate.election else "Pemilihan Geuchik"

    return CandidatePublicDetail(
        id=candidate.id,
        election_id=candidate.election_id,
        election_name=election_name,
        candidate_number=candidate.candidate_number,
        name=candidate.name,
        vision=candidate.vision,
        mission=candidate.mission,
        photo=candidate.photo,
        status=candidate.status.value if hasattr(candidate.status, 'value') else str(candidate.status)
    )

@router.put("/public/{candidate_id}", response_model=CandidatePublicDetail)
def update_candidate_public(
    candidate_id: int,
    candidate_in: CandidateSelfUpdate,
    token: str = Query(..., description="Token unik dari link kandidat"),
    db: Session = Depends(get_db)
):
    """
    Public endpoint: Allows a specific candidate to fill in or update their own
    full name, vision, mission, and uploaded profile photo via their unique link.
    """
    _require_candidate_token(candidate_id, token)
    candidate = crud_candidate.get_candidate(db, candidate_id=candidate_id)
    if not candidate:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Data kandidat tidak ditemukan."
        )

    if _election_has_votes(db, candidate.election_id):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Profil kandidat tidak dapat diubah melalui link publik setelah pemungutan suara dimulai.",
        )

    if candidate_in.name is not None and candidate_in.name.strip():
        candidate.name = candidate_in.name.strip()
    if candidate_in.vision is not None:
        candidate.vision = candidate_in.vision.strip()
    if candidate_in.mission is not None:
        candidate.mission = candidate_in.mission.strip()
    if candidate_in.photo is not None:
        candidate.photo = candidate_in.photo

    db.add(candidate)
    db.commit()
    db.refresh(candidate)

    # Audit log
    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=None,
        action="CANDIDATE_SELF_UPDATED_VIA_LINK",
        entity_type="Candidate",
        entity_id=candidate.id,
        metadata_info={"name": candidate.name, "candidate_number": candidate.candidate_number}
    ))

    election_name = candidate.election.name if candidate.election else "Pemilihan Geuchik"

    return CandidatePublicDetail(
        id=candidate.id,
        election_id=candidate.election_id,
        election_name=election_name,
        candidate_number=candidate.candidate_number,
        name=candidate.name,
        vision=candidate.vision,
        mission=candidate.mission,
        photo=candidate.photo,
        status=candidate.status.value if hasattr(candidate.status, 'value') else str(candidate.status)
    )

@router.get("/{candidate_id}/public-link")
def get_candidate_public_link(
    candidate_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Endpoint admin: membuat token/link publik yang aman untuk kandidat."""
    candidate = crud_candidate.get_candidate(db, candidate_id=candidate_id)
    if not candidate:
        raise HTTPException(status_code=404, detail="Candidate not found")

    token = create_candidate_link_token(candidate.id)
    return {
        "candidate_id": candidate.id,
        "token": token,
        "expires_in_hours": settings.CANDIDATE_LINK_EXPIRE_HOURS,
        "path": f"/lengkapi-kandidat/{candidate.id}?token={token}",
    }


@router.post("/", response_model=Candidate)
def create_candidate(
    candidate_in: CandidateCreate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    election = db.query(ElectionModel).filter(ElectionModel.id == candidate_in.election_id).first()
    if not election:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Election tidak ditemukan."
        )

    if _election_has_votes(db, election.id):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Tidak dapat menambah kandidat karena pemilihan sudah memiliki suara."
        )

    # Check if candidate_number is already registered in this election
    existing = db.query(CandidateModel).filter(
        CandidateModel.election_id == candidate_in.election_id,
        CandidateModel.candidate_number == candidate_in.candidate_number
    ).first()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Nomor urut {candidate_in.candidate_number} sudah terdaftar untuk kandidat '{existing.name}'."
        )

    candidate = crud_candidate.create_candidate(db=db, candidate=candidate_in)
    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=current_user.id,
        action="CANDIDATE_CREATED_BY_ADMIN",
        entity_type="Candidate",
        entity_id=candidate.id
    ))
    return candidate

@router.get("/", response_model=List[Candidate])
def read_candidates(
    skip: int = 0,
    limit: int = 100,
    election_id: Optional[int] = Query(None, description="Filter candidates by election ID"),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user)
):
    role_name = current_user.role.name if current_user.role else None
    target_election_id = election_id
    if target_election_id is None and role_name not in ("admin", "panitia"):
        active = (
            db.query(ElectionModel)
            .filter(ElectionModel.status == ElectionStatus.active)
            .order_by(ElectionModel.id.desc())
            .first()
        )
        if not active:
            return []
        target_election_id = active.id
    candidates = crud_candidate.get_candidates(db, skip=skip, limit=limit, election_id=target_election_id)
    return candidates

@router.get("/public-list", response_model=List[Candidate])
def read_public_candidates(
    election_id: Optional[int] = Query(None, description="Filter candidates by election ID"),
    db: Session = Depends(get_db),
):
    """Endpoint publik (read-only) untuk melihat profil kandidat aktif tanpa harus login."""
    target_election_id = election_id
    if target_election_id is None:
        active = (
            db.query(ElectionModel)
            .filter(ElectionModel.status == ElectionStatus.active)
            .order_by(ElectionModel.id.desc())
            .first()
        )
        if not active:
            return []
        target_election_id = active.id
    candidates = crud_candidate.get_candidates(db, skip=0, limit=100, election_id=target_election_id)
    return [c for c in candidates if c.status == CandidateStatus.active]

@router.get("/{candidate_id}", response_model=Candidate)
def read_candidate(
    candidate_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user)
):
    candidate = crud_candidate.get_candidate(db, candidate_id=candidate_id)
    if not candidate:
        raise HTTPException(status_code=404, detail="Candidate not found")
    return candidate

@router.put("/{candidate_id}", response_model=Candidate)
def update_candidate(
    candidate_id: int,
    candidate_in: CandidateUpdate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    db_candidate = crud_candidate.get_candidate(db, candidate_id=candidate_id)
    if not db_candidate:
        raise HTTPException(status_code=404, detail="Candidate not found")

    if _election_has_votes(db, db_candidate.election_id):
        identity_changed = (
            (candidate_in.name is not None and candidate_in.name.strip() != db_candidate.name)
            or (candidate_in.candidate_number is not None and candidate_in.candidate_number != db_candidate.candidate_number)
            or (candidate_in.status is not None and candidate_in.status != db_candidate.status)
        )
        if identity_changed:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Nama, nomor urut, dan status kandidat tidak dapat diubah karena pemilihan sudah memiliki suara."
            )

    if candidate_in.candidate_number is not None and candidate_in.candidate_number != db_candidate.candidate_number:
        duplicate = (
            db.query(CandidateModel)
            .filter(
                CandidateModel.election_id == db_candidate.election_id,
                CandidateModel.candidate_number == candidate_in.candidate_number,
                CandidateModel.id != candidate_id,
            )
            .first()
        )
        if duplicate:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Nomor urut {candidate_in.candidate_number} sudah dipakai kandidat '{duplicate.name}'.",
            )

    try:
        updated = crud_candidate.update_candidate(db=db, db_candidate=db_candidate, candidate_update=candidate_in)
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Nomor urut kandidat bentrok dengan kandidat lain pada pemilihan ini.",
        )

    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=current_user.id,
        action="CANDIDATE_UPDATED",
        entity_type="Candidate",
        entity_id=updated.id
    ))
    return updated

@router.delete("/{candidate_id}")
def delete_candidate(
    candidate_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    candidate = crud_candidate.get_candidate(db, candidate_id=candidate_id)
    has_vote = db.query(Vote).filter(Vote.candidate_id == candidate_id).first()
    if has_vote or (candidate and _election_has_votes(db, candidate.election_id)):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Kandidat tidak dapat dihapus karena pemilihan sudah memiliki suara."
        )

    try:
        deleted = crud_candidate.delete_candidate(db=db, candidate_id=candidate_id)
    except ValueError as e:
        db.rollback()
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(e))

    if not deleted:
        raise HTTPException(status_code=404, detail="Candidate not found")
    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=current_user.id,
        action="CANDIDATE_DELETED",
        entity_type="Candidate",
        entity_id=candidate_id
    ))
    return {"message": "Candidate deleted successfully"}
