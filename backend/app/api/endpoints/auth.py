from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy.orm import Session
from datetime import timedelta

from app.core.database import get_db
from app.core.config import settings
from app.models.user import UserStatus
from app.models.voter import Voter
from app.repositories import user as crud_user
from app.repositories import audit as crud_audit
from app.schemas.audit import AuditLogCreate
from app.utils.security import verify_password, create_access_token
from app.utils.rate_limit import (
    check_rate_limit,
    clear_rate_limit,
    ensure_not_rate_limited,
    get_client_ip,
    record_rate_limit_hit,
)

router = APIRouter()


def _client_info(request: Request) -> dict:
    return {
        "ip_address": request.client.host if request.client else None,
        "user_agent": request.headers.get("user-agent"),
    }


@router.post("/login")
def login(
    request: Request,
    db: Session = Depends(get_db),
    form_data: OAuth2PasswordRequestForm = Depends(),
):
    client_ip = get_client_ip(request)
    username = (form_data.username or "").strip()

    check_rate_limit(
        "login_ip",
        client_ip,
        max_requests=30,
        window_seconds=60,
        detail="Terlalu banyak permintaan login dari IP Anda. Coba lagi 1 menit.",
    )
    fail_key = f"{client_ip}:{username}"
    ensure_not_rate_limited(
        "login_fail",
        fail_key,
        max_requests=8,
        window_seconds=300,
        detail="Terlalu banyak percobaan kata sandi salah. Silakan coba lagi 5 menit lagi.",
    )

    # Support login with username OR with NIK
    user = crud_user.get_user_by_username(db, username=username)
    if not user:
        # Check if form_data.username is an NIK
        voter = db.query(Voter).filter(Voter.nik == username).first()
        if voter and voter.user:
            user = voter.user

    if not user or not verify_password(form_data.password, user.password_hash):
        record_rate_limit_hit("login_fail", fail_key, window_seconds=300)
        crud_audit.create_audit_log(db, AuditLogCreate(
            user_id=user.id if user else None,
            action="LOGIN_FAILED",
            entity_type="User",
            entity_id=user.id if user else None,
            metadata_info={"username": username, **_client_info(request)},
        ))
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="NIK/Username atau kata sandi salah. Silakan periksa kembali.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    clear_rate_limit("login_fail", fail_key)

    if user.status != UserStatus.active:
        crud_audit.create_audit_log(db, AuditLogCreate(
            user_id=user.id,
            action="LOGIN_BLOCKED_INACTIVE",
            entity_type="User",
            entity_id=user.id,
            metadata_info=_client_info(request),
        ))
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akun Anda tidak aktif. Hubungi panitia pemilihan.",
        )

    crud_audit.create_audit_log(db, AuditLogCreate(
        user_id=user.id,
        action="LOGIN_SUCCESS",
        entity_type="User",
        entity_id=user.id,
        metadata_info=_client_info(request),
    ))

    access_token_expires = timedelta(minutes=settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES)
    access_token = create_access_token(
        data={"sub": user.username, "role_id": user.role_id}, expires_delta=access_token_expires
    )
    return {
        "access_token": access_token,
        "token_type": "bearer",
        "username": user.username,
        "role_id": user.role_id,
        "role": user.role.name if user.role else None,
    }
