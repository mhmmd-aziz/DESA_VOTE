from typing import List
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.schemas.role import Role, RoleCreate
from app.repositories import role as crud_role
from app.api.deps import get_current_superadmin
from app.models.user import User

router = APIRouter()

@router.post("/", response_model=Role)
def create_role(
    role_in: RoleCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_superadmin),
):
    db_role = crud_role.get_role_by_name(db, name=role_in.name)
    if db_role:
        raise HTTPException(status_code=400, detail="Role already exists")
    return crud_role.create_role(db=db, role=role_in)

@router.get("/", response_model=List[Role])
def read_roles(
    skip: int = 0,
    limit: int = 100,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_superadmin),
):
    roles = crud_role.get_roles(db, skip=skip, limit=limit)
    return roles
