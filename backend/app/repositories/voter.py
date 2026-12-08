from sqlalchemy.orm import Session
from app.models.voter import Voter
from app.models.user import User
from app.models.voter_participation import VoterParticipation
from app.models.audit import AuditLog
from app.schemas.voter import VoterCreate, VoterUpdate


def get_voter(db: Session, voter_id: int):
    return db.query(Voter).filter(Voter.id == voter_id).first()


def get_voter_by_nik(db: Session, nik: str):
    return db.query(Voter).filter(Voter.nik == nik).first()


def get_voter_by_user_id(db: Session, user_id: int):
    return db.query(Voter).filter(Voter.user_id == user_id).first()


def get_voters(db: Session, skip: int = 0, limit: int = 1000, search: str | None = None):
    query = db.query(Voter)
    if search:
        pattern = f"%{search.strip()}%"
        query = query.filter((Voter.full_name.ilike(pattern)) | (Voter.nik.ilike(pattern)))
    return query.order_by(Voter.id.desc()).offset(skip).limit(limit).all()


def count_voters(db: Session, search: str | None = None) -> int:
    query = db.query(Voter)
    if search:
        pattern = f"%{search.strip()}%"
        query = query.filter((Voter.full_name.ilike(pattern)) | (Voter.nik.ilike(pattern)))
    return query.count()


def has_any_participation(db: Session, voter_id: int) -> bool:
    return (
        db.query(VoterParticipation.id)
        .filter(VoterParticipation.voter_id == voter_id)
        .first()
        is not None
    )


def create_voter(db: Session, voter: VoterCreate):
    db_voter = Voter(
        user_id=voter.user_id,
        nik=voter.nik,
        full_name=voter.full_name,
        face_embedding=voter.face_embedding,
        face_verified=voter.face_verified,
        has_voted=voter.has_voted,
        status=voter.status,
    )
    db.add(db_voter)
    db.commit()
    db.refresh(db_voter)
    return db_voter


def update_voter(db: Session, db_voter: Voter, voter_update: VoterUpdate):
    update_data = voter_update.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(db_voter, key, value)
    db.add(db_voter)
    db.commit()
    db.refresh(db_voter)
    return db_voter


def delete_voter(db: Session, voter_id: int) -> bool:
    db_voter = db.query(Voter).filter(Voter.id == voter_id).first()
    if not db_voter:
        return False

    # Partisipasi suara bersifat immutable. Pemilih yang sudah pernah memilih tidak boleh dihapus.
    if has_any_participation(db, voter_id) or db_voter.has_voted:
        raise ValueError("Voter sudah memiliki riwayat partisipasi suara dan tidak dapat dihapus.")

    user_id = db_voter.user_id

    # 1. Hapus profil pemilih
    db.delete(db_voter)

    # 2. Lepaskan foreign key pada audit_logs dan hapus akun user pemilih jika ada
    if user_id:
        db.query(AuditLog).filter(AuditLog.user_id == user_id).update(
            {"user_id": None}, synchronize_session=False
        )
        user = db.query(User).filter(User.id == user_id).first()
        if user:
            db.delete(user)

    db.commit()
    return True
