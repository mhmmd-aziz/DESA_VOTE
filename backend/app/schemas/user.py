from pydantic import BaseModel, ConfigDict, field_validator
from datetime import datetime
from typing import Optional
from app.models.user import UserStatus

class UserBase(BaseModel):
    username: str
    email: Optional[str] = None
    role_id: int
    status: UserStatus = UserStatus.active

    @field_validator("username")
    @classmethod
    def username_not_empty(cls, value: str) -> str:
        value = value.strip()
        if len(value) < 3:
            raise ValueError("Username minimal 3 karakter.")
        return value

class UserCreate(UserBase):
    password: str

    @field_validator("password")
    @classmethod
    def password_strength(cls, value: str) -> str:
        if len(value) < 8:
            raise ValueError("Password minimal 8 karakter.")
        if len(value.encode("utf-8")) > 72:
            raise ValueError("Password maksimal 72 byte.")
        return value

class UserUpdate(BaseModel):
    email: Optional[str] = None
    status: Optional[UserStatus] = None
    password: Optional[str] = None

class User(UserBase):
    id: int
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)
