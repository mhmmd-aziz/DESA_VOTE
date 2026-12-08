from app.core.database import Base

# Import semua models agar terdaftar saat Base.metadata.create_all() dipanggil
from app.models.role import Role
from app.models.user import User
from app.models.voter import Voter
from app.models.election import Election
from app.models.candidate import Candidate
from app.models.vote import Vote
from app.models.voter_participation import VoterParticipation
from app.models.blockchain import BlockchainTransaction
from app.models.audit import AuditLog
