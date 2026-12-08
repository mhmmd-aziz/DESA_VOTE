from sqlalchemy.orm import Session
from app.models.vote import Vote
from app.models.voter_participation import VoterParticipation
from app.schemas.vote import VoteCreate


def get_vote(db: Session, vote_id: int):
    return db.query(Vote).filter(Vote.id == vote_id).first()


def get_participation_by_voter_and_election(db: Session, voter_id: int, election_id: int):
    return (
        db.query(VoterParticipation)
        .filter(
            VoterParticipation.voter_id == voter_id,
            VoterParticipation.election_id == election_id,
        )
        .first()
    )


def create_vote(db: Session, vote: VoteCreate):
    db_vote = Vote(
        election_id=vote.election_id,
        candidate_id=vote.candidate_id,
        vote_hash=vote.vote_hash,
    )
    if vote.voted_at is not None:
        db_vote.voted_at = vote.voted_at
    db.add(db_vote)
    db.commit()
    db.refresh(db_vote)
    return db_vote
