from typing import List
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.schemas.user import User, UserCreate
from app.repositories import user as crud_user
from app.api.deps import get_current_user, get_current_superadmin
from app.models.role import Role
from app.models.user import User as UserModel

router = APIRouter()

@router.post("/", response_model=User)
def create_user(
    user_in: UserCreate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_superadmin),
):
    db_user = crud_user.get_user_by_username(db, username=user_in.username)
    if db_user:
        raise HTTPException(status_code=400, detail="Username already registered")
    role = db.query(Role).filter(Role.id == user_in.role_id).first()
    if not role:
        raise HTTPException(status_code=400, detail="Role ID tidak valid.")
    try:
        return crud_user.create_user(db=db, user=user_in)
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Username atau email sudah terdaftar.",
        )

@router.get("/me", response_model=User)
def read_user_me(
    current_user: UserModel = Depends(get_current_user)
):
    return current_user

@router.get("/", response_model=List[User])
def read_users(
    skip: int = 0,
    limit: int = 100,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_superadmin)
):
    users = crud_user.get_users(db, skip=skip, limit=limit)
    return users
