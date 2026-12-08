from typing import List
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.models.election import Election as ElectionModel, ElectionStatus
from app.schemas.election import Election, ElectionCreate, ElectionUpdate
from app.repositories import election as crud_election
from app.api.deps import get_current_user, get_current_admin
from app.models.user import User as UserModel
from app.models.vote import Vote
from app.models.voter_participation import VoterParticipation
from app.schemas.audit import AuditLogCreate
from app.repositories import audit as crud_audit

router = APIRouter()

@router.post("/", response_model=Election)
def create_election(
    election_in: ElectionCreate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    election = crud_election.create_election(db=db, election=election_in)
    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=current_user.id,
        action="ELECTION_CREATED",
        entity_type="Election",
        entity_id=election.id
    ))
    return election

@router.get("/public", response_model=List[Election])
def read_public_elections(
    db: Session = Depends(get_db)
):
    """Public endpoint: hanya menampilkan sesi aktif atau selesai (bukan draft/scheduled)."""
    return (
        db.query(ElectionModel)
        .filter(ElectionModel.status.in_([ElectionStatus.active, ElectionStatus.completed]))
        .order_by(ElectionModel.id.desc())
        .limit(100)
        .all()
    )

@router.get("/", response_model=List[Election])
def read_elections(
    skip: int = 0,
    limit: int = 100,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    elections = crud_election.get_elections(db, skip=skip, limit=limit)
    return elections

@router.get("/{election_id}", response_model=Election)
def read_election(
    election_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user)
):
    election = crud_election.get_election(db, election_id=election_id)
    if not election:
        raise HTTPException(status_code=404, detail="Election not found")
    return election

@router.put("/{election_id}", response_model=Election)
def update_election(
    election_id: int,
    election_in: ElectionUpdate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    db_election = crud_election.get_election(db, election_id=election_id)
    if not db_election:
        raise HTTPException(status_code=404, detail="Election not found")

    new_start = election_in.start_at if election_in.start_at is not None else db_election.start_at
    new_end = election_in.end_at if election_in.end_at is not None else db_election.end_at
    if new_end <= new_start:
        raise HTTPException(
            status_code=400,
            detail="Waktu berakhir harus setelah waktu mulai."
        )

    has_votes = (
        db.query(Vote.id).filter(Vote.election_id == election_id).first() is not None
        or db.query(VoterParticipation.id).filter(VoterParticipation.election_id == election_id).first() is not None
    )
    if has_votes:
        schedule_changed = (
            new_start.replace(second=0, microsecond=0) != db_election.start_at.replace(second=0, microsecond=0)
            or new_end.replace(second=0, microsecond=0) != db_election.end_at.replace(second=0, microsecond=0)
        )
        name_changed = election_in.name is not None and election_in.name.strip() != db_election.name
        desc_changed = (
            election_in.description is not None
            and (election_in.description.strip() or None) != (db_election.description or None)
        )
        # Hanya izinkan penutupan pemilihan (mis. -> completed); tolak revert ke draft/scheduled/cancelled.
        invalid_status_revert = (
            election_in.status is not None
            and election_in.status != db_election.status
            and election_in.status != ElectionStatus.completed
        )
        if schedule_changed or name_changed or desc_changed or invalid_status_revert:
            raise HTTPException(
                status_code=409,
                detail="Nama, deskripsi, jadwal, dan pembatalan pemilihan tidak dapat diubah karena sudah memiliki suara.",
            )

    updated = crud_election.update_election(db=db, db_election=db_election, election_update=election_in)
    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=current_user.id,
        action="ELECTION_UPDATED",
        entity_type="Election",
        entity_id=updated.id
    ))
    return updated

@router.delete("/{election_id}")
def delete_election(
    election_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin)
):
    has_vote = (
        db.query(Vote.id).filter(Vote.election_id == election_id).first() is not None
        or db.query(VoterParticipation.id).filter(VoterParticipation.election_id == election_id).first() is not None
    )
    if has_vote:
        raise HTTPException(
            status_code=409,
            detail="Pemilihan sudah memiliki suara dan tidak dapat dihapus."
        )

    try:
        deleted = crud_election.delete_election(db=db, election_id=election_id)
    except ValueError as e:
        db.rollback()
        raise HTTPException(status_code=409, detail=str(e))

    if not deleted:
        raise HTTPException(status_code=404, detail="Election not found")
    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=current_user.id,
        action="ELECTION_DELETED",
        entity_type="Election",
        entity_id=election_id
    ))
    return {"message": "Election deleted successfully"}


class QuickCountToggleRequest(BaseModel):
    released: bool


@router.post("/{election_id}/quick-count", response_model=Election)
def toggle_quick_count_release(
    election_id: int,
    payload: QuickCountToggleRequest,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Rilis atau tarik publikasi hasil Quick Count ke aplikasi pemilih."""
    db_election = crud_election.get_election(db, election_id=election_id)
    if not db_election:
        raise HTTPException(status_code=404, detail="Election not found")

    db_election.quick_count_released = bool(payload.released)
    db.add(db_election)
    db.commit()
    db.refresh(db_election)

    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=current_user.id,
            action="QUICK_COUNT_RELEASED" if db_election.quick_count_released else "QUICK_COUNT_HIDDEN",
            entity_type="Election",
            entity_id=db_election.id,
            metadata_info={"election_name": db_election.name, "released": db_election.quick_count_released},
        ),
    )
    return db_election
