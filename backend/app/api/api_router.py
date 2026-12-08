from fastapi import APIRouter

from app.api.endpoints import auth, users, roles, voters, elections, candidates, votes, audits, reports, blockchain

api_router = APIRouter()
api_router.include_router(auth.router, prefix="/auth", tags=["auth"])
api_router.include_router(users.router, prefix="/users", tags=["users"])
api_router.include_router(roles.router, prefix="/roles", tags=["roles"])
api_router.include_router(voters.router, prefix="/voters", tags=["voters"])
api_router.include_router(elections.router, prefix="/elections", tags=["elections"])
api_router.include_router(candidates.router, prefix="/candidates", tags=["candidates"])
api_router.include_router(votes.router, prefix="/votes", tags=["votes"])
api_router.include_router(audits.router, prefix="/audits", tags=["audits"])
api_router.include_router(reports.router, prefix="/reports", tags=["reports"])
api_router.include_router(blockchain.router, prefix="/blockchain", tags=["blockchain"])
