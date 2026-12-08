from typing import List, Optional
from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.schemas.audit import AuditLog
from app.repositories import audit as crud_audit
from app.api.deps import get_current_admin
from app.models.user import User as UserModel

router = APIRouter()


@router.get("/", response_model=List[AuditLog])
def read_audit_logs(
    response: Response,
    skip: int = Query(0, ge=0),
    limit: int = Query(200, ge=1, le=1000),
    search: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    total = crud_audit.count_audit_logs(db, search=search)
    response.headers["X-Total-Count"] = str(total)
    logs = crud_audit.get_audit_logs(db, skip=skip, limit=limit, search=search)
    return logs
