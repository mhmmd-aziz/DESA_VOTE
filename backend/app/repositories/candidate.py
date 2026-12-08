from sqlalchemy.orm import Session
from app.models.candidate import Candidate
from app.models.vote import Vote
from app.schemas.candidate import CandidateCreate, CandidateUpdate

def get_candidate(db: Session, candidate_id: int):
    return db.query(Candidate).filter(Candidate.id == candidate_id).first()

def get_candidates(db: Session, skip: int = 0, limit: int = 100, election_id: int = None):
    query = db.query(Candidate)
    if election_id:
        query = query.filter(Candidate.election_id == election_id)
    return query.order_by(Candidate.candidate_number.asc(), Candidate.id.asc()).offset(skip).limit(limit).all()

def create_candidate(db: Session, candidate: CandidateCreate):
    db_candidate = Candidate(
        election_id=candidate.election_id,
        candidate_number=candidate.candidate_number,
        name=candidate.name,
        vision=candidate.vision,
        mission=candidate.mission,
        photo=candidate.photo,
        status=candidate.status
    )
    db.add(db_candidate)
    db.commit()
    db.refresh(db_candidate)
    return db_candidate

def update_candidate(db: Session, db_candidate: Candidate, candidate_update: CandidateUpdate):
    update_data = candidate_update.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(db_candidate, key, value)
    
    db.add(db_candidate)
    db.commit()
    db.refresh(db_candidate)
    return db_candidate

def delete_candidate(db: Session, candidate_id: int) -> bool:
    db_candidate = db.query(Candidate).filter(Candidate.id == candidate_id).first()
    if not db_candidate:
        return False

    # Vote bersifat immutable; kandidat yang sudah menerima suara tidak boleh dihapus.
    if db.query(Vote).filter(Vote.candidate_id == candidate_id).first():
        raise ValueError("Kandidat sudah memiliki suara dan tidak dapat dihapus.")

    db.delete(db_candidate)
    db.commit()
    return True
