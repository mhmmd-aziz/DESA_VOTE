from sqlalchemy.orm import Session
from app.models.election import Election
from app.models.candidate import Candidate
from app.models.vote import Vote
from app.models.voter_participation import VoterParticipation
from app.schemas.election import ElectionCreate, ElectionUpdate

def get_election(db: Session, election_id: int):
    return db.query(Election).filter(Election.id == election_id).first()

def get_elections(db: Session, skip: int = 0, limit: int = 100):
    return db.query(Election).order_by(Election.id.desc()).offset(skip).limit(limit).all()

def create_election(db: Session, election: ElectionCreate):
    db_election = Election(
        name=election.name,
        description=election.description,
        start_at=election.start_at,
        end_at=election.end_at,
        status=election.status,
        quick_count_released=election.quick_count_released,
    )
    db.add(db_election)
    db.commit()
    db.refresh(db_election)
    return db_election

def update_election(db: Session, db_election: Election, election_update: ElectionUpdate):
    update_data = election_update.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(db_election, key, value)
    
    db.add(db_election)
    db.commit()
    db.refresh(db_election)
    return db_election

def delete_election(db: Session, election_id: int) -> bool:
    db_election = db.query(Election).filter(Election.id == election_id).first()
    if not db_election:
        return False

    # Vote dan blockchain transaction bersifat immutable. Pemilihan yang sudah
    # memiliki suara tidak boleh dihapus.
    if (
        db.query(Vote).filter(Vote.election_id == election_id).first()
        or db.query(VoterParticipation).filter(VoterParticipation.election_id == election_id).first()
    ):
        raise ValueError("Pemilihan sudah memiliki suara dan tidak dapat dihapus.")

    # Hapus kandidat yang belum menerima suara, lalu hapus pemilihan.
    db.query(Candidate).filter(Candidate.election_id == election_id).delete(synchronize_session=False)
    db.delete(db_election)
    db.commit()
    return True
