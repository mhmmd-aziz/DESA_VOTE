import re
from pydantic import BaseModel, ConfigDict, field_validator
from datetime import datetime
from typing import List, Optional
from app.models.voter import VoterStatus

NIK_PATTERN = r"^\d{16}$"


def _validate_nik(value: str) -> str:
    value = (value or "").strip()
    if not re.fullmatch(NIK_PATTERN, value):
        raise ValueError("NIK harus terdiri dari 16 digit angka.")
    return value


class VoterBase(BaseModel):
    user_id: Optional[int] = None
    nik: str
    full_name: str
    face_verified: bool = False
    has_voted: bool = False
    status: VoterStatus = VoterStatus.pending

class VoterCreate(VoterBase):
    face_embedding: Optional[str] = None

class VoterDptCreate(BaseModel):
    nik: str
    full_name: str

    @field_validator("nik")
    @classmethod
    def nik_valid(cls, value: str) -> str:
        return _validate_nik(value)

    @field_validator("full_name")
    @classmethod
    def full_name_valid(cls, value: str) -> str:
        value = (value or "").strip()
        if len(value) < 3:
            raise ValueError("Nama lengkap minimal 3 karakter.")
        return value

class VoterCheckNikResponse(BaseModel):
    nik: str
    # Nama disamarkan agar endpoint publik tidak bisa dipakai untuk enumerasi warga.
    full_name: str
    is_registered_in_dpt: bool
    is_account_active: bool
    is_face_enrolled: bool

class VoterActivateRequest(BaseModel):
    nik: str
    # Nama lengkap wajib cocok dengan DPT sebagai faktor verifikasi tambahan.
    full_name: str
    password: str

    @field_validator("nik")
    @classmethod
    def nik_valid(cls, value: str) -> str:
        return _validate_nik(value)

    @field_validator("full_name")
    @classmethod
    def full_name_valid(cls, value: str) -> str:
        value = (value or "").strip()
        if len(value) < 3:
            raise ValueError("Nama lengkap minimal 3 karakter.")
        return value

    @field_validator("password")
    @classmethod
    def password_strength(cls, value: str) -> str:
        if len(value) < 8:
            raise ValueError("Kata sandi minimal 8 karakter.")
        if len(value.encode("utf-8")) > 72:
            raise ValueError("Kata sandi maksimal 72 byte.")
        return value

class VoterEnrollFaceRequest(BaseModel):
    face_image_base64: Optional[str] = None
    liveness_frames: Optional[List[str]] = None
    challenge_token: Optional[str] = None

    @field_validator("face_image_base64")
    @classmethod
    def image_size_limit(cls, value: Optional[str]) -> Optional[str]:
        # Batasi ~6 MB base64 agar payload raksasa tidak membanjiri server/DB.
        if value is not None and len(value) > 8_000_000:
            raise ValueError("Ukuran foto wajah terlalu besar (maksimal ±6 MB).")
        return value

    @field_validator("liveness_frames")
    @classmethod
    def frames_limit(cls, frames: Optional[List[str]]) -> Optional[List[str]]:
        if frames is None:
            return None
        if len(frames) > 10:
            raise ValueError("Maksimal 10 frame liveness diperbolehkan.")
        for frame in frames:
            if not frame or len(frame) > 8_000_000:
                raise ValueError("Ukuran salah satu frame wajah terlalu besar (maksimal ±6 MB).")
        return frames

class VoterUpdate(BaseModel):
    full_name: Optional[str] = None
    nik: Optional[str] = None
    status: Optional[VoterStatus] = None
    face_verified: Optional[bool] = None

    @field_validator("nik")
    @classmethod
    def nik_valid(cls, value: Optional[str]) -> Optional[str]:
        return _validate_nik(value) if value is not None else None

    @field_validator("full_name")
    @classmethod
    def full_name_valid(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return None
        value = value.strip()
        if len(value) < 3:
            raise ValueError("Nama lengkap minimal 3 karakter.")
        return value

class VoterRegisterWithFace(BaseModel):
    nik: str
    full_name: str
    username: str
    password: str
    email: Optional[str] = None
    face_image_base64: str

class Voter(VoterBase):
    id: int
    face_verified_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)
