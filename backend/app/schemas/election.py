from pydantic import BaseModel, ConfigDict, field_serializer, field_validator, model_validator
from datetime import datetime, timezone
from typing import Optional
from app.models.election import ElectionStatus


def _to_utc_naive(value: datetime) -> datetime:
    """Normalisasi datetime masuk ke UTC tanpa tzinfo (format penyimpanan DB)."""
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


class ElectionBase(BaseModel):
    name: str
    description: Optional[str] = None
    start_at: datetime
    end_at: datetime
    status: ElectionStatus = ElectionStatus.draft
    quick_count_released: bool = False

    @field_validator("name")
    @classmethod
    def name_not_empty(cls, value: str) -> str:
        value = (value or "").strip()
        if len(value) < 3:
            raise ValueError("Nama pemilihan minimal 3 karakter.")
        return value

    @field_validator("start_at", "end_at")
    @classmethod
    def normalize_period(cls, value: datetime) -> datetime:
        return _to_utc_naive(value)

    @model_validator(mode="after")
    def validate_period(self):
        if self.end_at <= self.start_at:
            raise ValueError("Waktu berakhir harus setelah waktu mulai.")
        return self

class ElectionCreate(ElectionBase):
    pass

class ElectionUpdate(BaseModel):
    name: Optional[str] = None
    description: Optional[str] = None
    start_at: Optional[datetime] = None
    end_at: Optional[datetime] = None
    status: Optional[ElectionStatus] = None
    quick_count_released: Optional[bool] = None

    @field_validator("start_at", "end_at")
    @classmethod
    def normalize_period(cls, value: Optional[datetime]) -> Optional[datetime]:
        return _to_utc_naive(value) if value is not None else None

    @model_validator(mode="after")
    def validate_period(self):
        if self.start_at and self.end_at and self.end_at <= self.start_at:
            raise ValueError("Waktu berakhir harus setelah waktu mulai.")
        return self

class Election(ElectionBase):
    id: int
    created_at: datetime
    updated_at: datetime

    @field_serializer("start_at", "end_at", "created_at", "updated_at")
    def serialize_datetime(self, value: datetime) -> str:
        """Kirim ISO-8601 dengan offset UTC agar browser tidak salah tafsir."""
        if value.tzinfo is None:
            value = value.replace(tzinfo=timezone.utc)
        else:
            value = value.astimezone(timezone.utc)
        return value.isoformat()

    model_config = ConfigDict(from_attributes=True)
