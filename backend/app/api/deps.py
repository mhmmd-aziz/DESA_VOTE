from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer
from jose import jwt, JWTError
from sqlalchemy.orm import Session
from app.core.config import settings
from app.core.database import get_db
from app.repositories import user as crud_user
from app.models.user import User, UserStatus

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="api/auth/login")

def get_current_user(db: Session = Depends(get_db), token: str = Depends(oauth2_scheme)) -> User:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, settings.JWT_SECRET_KEY, algorithms=[settings.JWT_ALGORITHM])
        username: str = payload.get("sub")
        if username is None:
            raise credentials_exception
    except JWTError:
        raise credentials_exception

    user = crud_user.get_user_by_username(db, username=username)
    if user is None:
        raise credentials_exception

    # Akun yang dinonaktifkan/ditangguhkan tidak boleh memakai token lama.
    if user.status != UserStatus.active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akun Anda tidak aktif. Hubungi panitia pemilihan.",
        )
    return user


def require_roles(*allowed_roles: str):
    """Dependency factory untuk membatasi endpoint berdasarkan role backend.

    Role selalu diambil dari database, bukan dari klaim frontend/JWT.
    """
    def dependency(current_user: User = Depends(get_current_user)) -> User:
        role_name = current_user.role.name if current_user.role else None
        if role_name not in allowed_roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Akses ditolak. Endpoint ini hanya untuk panitia/admin.",
            )
        return current_user
    return dependency


# Admin dan panitia boleh mengelola data pemilihan.
get_current_admin = require_roles("admin", "panitia")
# Hanya super-admin (role "admin") yang boleh mengelola akun staf & role RBAC.
get_current_superadmin = require_roles("admin")
