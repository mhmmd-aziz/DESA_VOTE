import base64
import hashlib
import hmac
import secrets
import threading
import time
from passlib.context import CryptContext
from cryptography.fernet import Fernet, InvalidToken
from datetime import datetime, timedelta, timezone
from jose import jwt
from app.core.config import settings

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
_EMBEDDING_ENC_PREFIX = "enc:v1:"


def verify_password(plain_password: str, hashed_password: str) -> bool:
    if not plain_password or not hashed_password:
        return False
    # Pastikan input >72 byte pada bcrypt baru tidak melempar ValueError -> 500.
    if len(plain_password.encode("utf-8")) > 72:
        return False
    try:
        return pwd_context.verify(plain_password, hashed_password)
    except ValueError:
        return False


def get_password_hash(password: str) -> str:
    if len(password.encode("utf-8")) > 72:
        raise ValueError("Kata sandi maksimal 72 byte.")
    return pwd_context.hash(password)

def create_access_token(data: dict, expires_delta: timedelta | None = None):
    to_encode = data.copy()
    now = datetime.now(timezone.utc)
    if expires_delta:
        expire = now + expires_delta
    else:
        expire = now + timedelta(minutes=settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM)
    return encoded_jwt


def build_vote_canonical(vote_id: int, election_id: int, candidate_id: int, voted_at: datetime) -> str:
    """Representasi kanonik deterministik untuk hash suara.

    Sengaja TIDAK memuat identitas pemilih. Timestamp dipotong ke detik agar
    hasilnya sama persis setelah data dibaca ulang dari database.
    """
    timestamp = voted_at.replace(tzinfo=None, microsecond=0).isoformat()
    return f"{vote_id}|{election_id}|{candidate_id}|{timestamp}"


def generate_vote_hash(vote_id: int, election_id: int, candidate_id: int, voted_at: datetime) -> str:
    canonical = build_vote_canonical(vote_id, election_id, candidate_id, voted_at)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def _candidate_link_secret() -> bytes:
    return (settings.CANDIDATE_LINK_SECRET or settings.JWT_SECRET_KEY).encode("utf-8")


def create_candidate_link_token(candidate_id: int, expires_hours: int | None = None) -> str:
    """Token HMAC bertanda kedaluwarsa untuk link publik kandidat."""
    ttl_hours = expires_hours if expires_hours is not None else settings.CANDIDATE_LINK_EXPIRE_HOURS
    expires_ts = int(time.time()) + max(1, int(ttl_hours)) * 3600
    message = f"candidate-public-link:{candidate_id}:{expires_ts}".encode("utf-8")
    sig = hmac.new(_candidate_link_secret(), message, hashlib.sha256).hexdigest()
    return f"{expires_ts}.{sig}"


def verify_candidate_link_token(candidate_id: int, token: str) -> bool:
    if not token or "." not in token:
        return False
    raw_exp, raw_sig = token.split(".", 1)
    if not raw_exp.isdigit() or not raw_sig:
        return False
    expires_ts = int(raw_exp)
    if expires_ts < int(time.time()):
        return False
    message = f"candidate-public-link:{candidate_id}:{expires_ts}".encode("utf-8")
    expected_sig = hmac.new(_candidate_link_secret(), message, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected_sig, raw_sig)


def _embedding_fernet() -> Fernet:
    raw_secret = (settings.FACE_EMBEDDING_SECRET or settings.JWT_SECRET_KEY).encode("utf-8")
    digest = hashlib.sha256(raw_secret).digest()
    return Fernet(base64.urlsafe_b64encode(digest))


def encrypt_face_embedding(plaintext_json: str) -> str:
    """Enkripsi vektor embedding sebelum disimpan ke database."""
    token = _embedding_fernet().encrypt(plaintext_json.encode("utf-8")).decode("utf-8")
    return f"{_EMBEDDING_ENC_PREFIX}{token}"


def decrypt_face_embedding(stored_value: str) -> str | None:
    """Dekripsi vektor embedding; tetap dukung JSON plaintext lama jika masih valid."""
    if not stored_value:
        return None
    if stored_value.startswith(_EMBEDDING_ENC_PREFIX):
        token = stored_value[len(_EMBEDDING_ENC_PREFIX):].encode("utf-8")
        try:
            return _embedding_fernet().decrypt(token).decode("utf-8")
        except InvalidToken:
            return None
    return stored_value


_LIVENESS_NONCE_LOCK = threading.Lock()
_USED_LIVENESS_NONCES: dict[str, int] = {}

LIVENESS_CHALLENGES: dict[str, str] = {
    "turn_head": "Hadap LURUS lalu palingkan kepala perlahan ke KIRI atau KANAN.",
    "nod_head": "Hadap LURUS lalu anggukkan kepala naik-turun perlahan.",
}


def _liveness_secret() -> bytes:
    return (settings.FACE_EMBEDDING_SECRET or settings.JWT_SECRET_KEY).encode("utf-8")


def create_liveness_challenge(user_id: int) -> dict:
    """Buat token tantangan liveness berbatas waktu dan sekali pakai."""
    challenge_type = secrets.choice(list(LIVENESS_CHALLENGES.keys()))
    nonce = secrets.token_hex(12)
    ttl = max(30, int(settings.FACE_LIVENESS_CHALLENGE_TTL_SECONDS))
    expires_ts = int(time.time()) + ttl
    payload = f"{user_id}:{challenge_type}:{nonce}:{expires_ts}"
    sig = hmac.new(_liveness_secret(), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    token = f"{payload}:{sig}"
    return {
        "challenge_token": token,
        "challenge_type": challenge_type,
        "instruction": LIVENESS_CHALLENGES[challenge_type],
        "expires_in_seconds": ttl,
    }


def verify_liveness_challenge(token: str | None, user_id: int, consume: bool = True) -> str:
    """Verifikasi token tantangan liveness; tolak jika kedaluwarsa, salah user, atau replay."""
    if not token or not isinstance(token, str):
        raise ValueError("Token tantangan keaktifan (liveness) wajib disertakan. Silakan mulai ulang pemindaian wajah.")

    parts = token.strip().split(":")
    if len(parts) != 5:
        raise ValueError("Format token liveness tidak valid. Silakan ulangi pemindaian wajah.")

    raw_uid, challenge_type, nonce, raw_exp, raw_sig = parts
    if not raw_uid.isdigit() or int(raw_uid) != int(user_id):
        raise ValueError("Token liveness tidak cocok dengan akun Anda.")
    if challenge_type not in LIVENESS_CHALLENGES:
        raise ValueError("Jenis tantangan liveness tidak dikenal.")
    if not raw_exp.isdigit():
        raise ValueError("Token liveness tidak valid.")

    expires_ts = int(raw_exp)
    now_ts = int(time.time())
    if expires_ts < now_ts:
        raise ValueError("Waktu sesi pemindaian wajah habis. Silakan tekan Scan Ulang.")

    payload = f"{raw_uid}:{challenge_type}:{nonce}:{raw_exp}"
    expected_sig = hmac.new(_liveness_secret(), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected_sig, raw_sig):
        raise ValueError("Tanda tangan tantangan liveness tidak sah.")

    if consume:
        with _LIVENESS_NONCE_LOCK:
            expired_keys = [k for k, exp in _USED_LIVENESS_NONCES.items() if exp < now_ts]
            for key in expired_keys:
                _USED_LIVENESS_NONCES.pop(key, None)
            if nonce in _USED_LIVENESS_NONCES:
                raise ValueError("Sesi pemindaian wajah sudah dipakai. Silakan ambil pemindaian baru.")
            _USED_LIVENESS_NONCES[nonce] = expires_ts

    return challenge_type
