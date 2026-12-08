from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict
from typing import Optional

class Settings(BaseSettings):
    APP_NAME: str = "Geuchik Election System"
    APP_ENV: str = "development"
    DEBUG: bool = True
    
    DATABASE_URL: str
    
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    JWT_ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440
    
    BLOCKCHAIN_NETWORK: str = "development"
    BLOCKCHAIN_RPC_URL: Optional[str] = None
    BLOCKCHAIN_PRIVATE_KEY: Optional[str] = None
    BLOCKCHAIN_CONTRACT_ADDRESS: Optional[str] = None
    
    # Ambang cosine similarity SFace. Rekomendasi OpenCV: 0.363.
    # 0.40 memberi toleransi wajar untuk kamera HP rumahan namun tetap ketat terhadap wajah berbeda.
    FACE_MATCH_THRESHOLD: float = 0.40
    # Verifikasi wajah dianggap valid hanya selama N menit setelah berhasil.
    FACE_VERIFICATION_VALID_MINUTES: int = 15
    # Direktori cache model ONNX YuNet/SFace (relatif terhadap folder backend).
    FACE_MODEL_DIR: str = "models"
    # Liveness aktif multi-frame + anti-spoof layar HP/foto.
    REQUIRE_ACTIVE_LIVENESS: bool = True
    FACE_LIVENESS_MIN_YAW_SPAN: float = 0.12
    FACE_LIVENESS_MIN_PITCH_SPAN: float = 0.08
    FACE_LIVENESS_CHALLENGE_TTL_SECONDS: int = 180

    # Origin yang diizinkan untuk CORS, dipisahkan koma.
    CORS_ORIGINS: str = (
        "http://localhost:5173,http://127.0.0.1:5173,"
        "http://localhost:3000,http://127.0.0.1:3000"
    )
    # Izinkan akses admin/halaman publik kandidat lewat IP jaringan lokal (Wi-Fi/LAN).
    CORS_ORIGIN_REGEX: Optional[str] = (
        r"^https?://(localhost|127\.0\.0\.1|192\.168\.\d{1,3}\.\d{1,3}|"
        r"10\.\d{1,3}\.\d{1,3}\.\d{1,3}|172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3})(:\d+)?$"
    )

    # Secret khusus untuk link publik kandidat & enkripsi embedding. Jika kosong, memakai JWT_SECRET_KEY.
    CANDIDATE_LINK_SECRET: Optional[str] = None
    CANDIDATE_LINK_EXPIRE_HOURS: int = 168
    FACE_EMBEDDING_SECRET: Optional[str] = None

    # Kebijakan operasional pemilihan & blockchain:
    # Jika BLOCKCHAIN_REQUIRED=true, pencoblosan ditolak (503) bila konfigurasi/node blockchain mati.
    BLOCKCHAIN_REQUIRED: bool = False
    # Jika PUBLIC_LIVE_RESULTS=false, hitung cepat publik hanya terbuka setelah pemilihan berstatus completed.
    PUBLIC_LIVE_RESULTS: bool = False

    @field_validator("DEBUG", mode="before")
    @classmethod
    def parse_debug_env(cls, value):
        # Beberapa lingkungan Windows menyetel env DEBUG=release atau string lain.
        if isinstance(value, bool):
            return value
        if isinstance(value, str):
            normalized = value.strip().lower()
            if normalized in {"1", "true", "yes", "on", "debug", "dev", "development"}:
                return True
            if normalized in {"0", "false", "no", "off", "release", "prod", "production"}:
                return False
        return bool(value)

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

settings = Settings()
