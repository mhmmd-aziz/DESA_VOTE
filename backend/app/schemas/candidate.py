from pydantic import BaseModel, ConfigDict, field_validator
from datetime import datetime
from typing import Optional
from app.models.candidate import CandidateStatus

MAX_PHOTO_LENGTH = 7_000_000  # ~5 MB gambar setelah base64


def _validate_photo(value: Optional[str]) -> Optional[str]:
    if value is None:
        return value
    if len(value) > MAX_PHOTO_LENGTH:
        raise ValueError("Ukuran foto maksimal 5 MB.")
    if not value.startswith("data:image/"):
        raise ValueError("Foto harus berupa data URL gambar (data:image/...).")
    return value


class CandidateBase(BaseModel):
    election_id: int
    candidate_number: int
    name: str
    vision: Optional[str] = None
    mission: Optional[str] = None
    status: CandidateStatus = CandidateStatus.active

    @field_validator("candidate_number")
    @classmethod
    def candidate_number_positive(cls, value: int) -> int:
        if value < 1:
            raise ValueError("Nomor urut kandidat minimal 1.")
        return value

    @field_validator("name")
    @classmethod
    def name_not_empty(cls, value: str) -> str:
        value = (value or "").strip()
        if len(value) < 3:
            raise ValueError("Nama kandidat minimal 3 karakter.")
        return value

class CandidateCreate(CandidateBase):
    photo: Optional[str] = None

    @field_validator("photo")
    @classmethod
    def photo_valid(cls, value: Optional[str]) -> Optional[str]:
        return _validate_photo(value)

class CandidateUpdate(BaseModel):
    name: Optional[str] = None
    candidate_number: Optional[int] = None
    vision: Optional[str] = None
    mission: Optional[str] = None
    photo: Optional[str] = None
    status: Optional[CandidateStatus] = None

    @field_validator("candidate_number")
    @classmethod
    def candidate_number_positive(cls, value: Optional[int]) -> Optional[int]:
        if value is not None and value < 1:
            raise ValueError("Nomor urut kandidat minimal 1.")
        return value

    @field_validator("name")
    @classmethod
    def name_not_empty(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return value
        cleaned = value.strip()
        if len(cleaned) < 3:
            raise ValueError("Nama kandidat minimal 3 karakter.")
        return cleaned

    @field_validator("photo")
    @classmethod
    def photo_valid(cls, value: Optional[str]) -> Optional[str]:
        return _validate_photo(value)

class CandidateSelfUpdate(BaseModel):
    name: Optional[str] = None
    vision: Optional[str] = None
    mission: Optional[str] = None
    photo: Optional[str] = None

    @field_validator("name")
    @classmethod
    def name_not_empty(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return value
        cleaned = value.strip()
        if len(cleaned) < 3:
            raise ValueError("Nama kandidat minimal 3 karakter.")
        return cleaned

    @field_validator("photo")
    @classmethod
    def photo_valid(cls, value: Optional[str]) -> Optional[str]:
        return _validate_photo(value)

class CandidatePublicDetail(BaseModel):
    id: int
    election_id: int
    election_name: str
    candidate_number: int
    name: str
    vision: Optional[str] = None
    mission: Optional[str] = None
    photo: Optional[str] = None
    status: str

class Candidate(CandidateBase):
    id: int
    photo: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)
