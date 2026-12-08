from typing import List, Optional
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.core.config import settings
from app.models.election import Election, ElectionStatus
from app.models.role import Role
from app.models.user import User as UserModel, UserStatus
from app.models.voter import Voter as VoterModel, VoterStatus
from app.models.voter_participation import VoterParticipation
from app.schemas.voter import (
    Voter,
    VoterCreate,
    VoterUpdate,
    VoterDptCreate,
    VoterCheckNikResponse,
    VoterActivateRequest,
    VoterEnrollFaceRequest,
)
from app.repositories import voter as crud_voter
from app.api.deps import get_current_user, get_current_admin
from app.schemas.audit import AuditLogCreate
from app.repositories import audit as crud_audit
from app.utils.security import (
    get_password_hash,
    create_access_token,
    encrypt_face_embedding,
    create_liveness_challenge,
    verify_liveness_challenge,
)
from app.utils.rate_limit import (
    check_rate_limit,
    clear_rate_limit,
    ensure_not_rate_limited,
    get_client_ip,
    record_rate_limit_hit,
)
from app.services import face_service
from pydantic import BaseModel, field_validator

router = APIRouter()


def _utc_naive_now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _mask_name(name: str) -> str:
    """Samarkan nama untuk endpoint publik (mis. 'Muhammad Zulfikar' -> 'M******d Z******r')."""
    parts = []
    for word in (name or "").split():
        if len(word) <= 2:
            parts.append(word[:1] + "*")
        else:
            parts.append(word[:1] + "*" * (len(word) - 2) + word[-1])
    return " ".join(parts)


# -------------------------------------------------------------
# 1. ADMIN ENDPOINTS (PENDAFTARAN DPT)
# -------------------------------------------------------------

@router.post("/dpt", response_model=Voter)
def create_dpt_voter(
    req: VoterDptCreate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Panitia/Admin mendaftarkan DPT (NIK dan Nama Lengkap saja)."""
    existing = crud_voter.get_voter_by_nik(db, nik=req.nik)
    if existing:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"NIK {req.nik} sudah terdaftar dalam DPT Gampong.",
        )

    voter_create = VoterCreate(
        user_id=None,
        nik=req.nik,
        full_name=req.full_name,
        face_embedding=None,
        face_verified=False,
        has_voted=False,
        status=VoterStatus.pending,
    )
    try:
        new_voter = crud_voter.create_voter(db=db, voter=voter_create)
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"NIK {req.nik} sudah terdaftar dalam DPT Gampong.",
        )

    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=current_user.id,
            action="DPT_VOTER_REGISTERED",
            entity_type="Voter",
            entity_id=new_voter.id,
            metadata_info={"nik": req.nik, "full_name": req.full_name},
        ),
    )

    return new_voter


# -------------------------------------------------------------
# 2. PUBLIC / MOBILE USER REGISTRATION & ACTIVATION ENDPOINTS
# -------------------------------------------------------------

@router.get("/check-nik/{nik}", response_model=VoterCheckNikResponse)
def check_nik_status(nik: str, request: Request, db: Session = Depends(get_db)):
    """Cek apakah NIK warga terdaftar di DPT, aktif, dan sudah rekam wajah."""
    check_rate_limit(
        "check_nik",
        get_client_ip(request),
        max_requests=30,
        window_seconds=60,
        detail="Terlalu banyak pengecekan NIK. Silakan tunggu sebentar.",
    )
    voter = crud_voter.get_voter_by_nik(db, nik=nik)
    if not voter:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"NIK '{nik}' belum terdaftar dalam DPT Gampong. Silakan hubungi panitia pemilihan.",
        )
    return VoterCheckNikResponse(
        nik=voter.nik,
        full_name=_mask_name(voter.full_name),
        is_registered_in_dpt=True,
        is_account_active=voter.user_id is not None,
        is_face_enrolled=bool(
            face_service.is_current_embedding(voter.face_embedding) and voter.face_verified
        ),
    )


@router.post("/activate")
def activate_voter_account(
    req: VoterActivateRequest,
    request: Request,
    db: Session = Depends(get_db),
):
    """Warga mengaktifkan akun dan membuat kata sandi sendiri berdasarkan NIK DPT."""
    client_ip = get_client_ip(request)
    check_rate_limit(
        "activate_ip",
        client_ip,
        max_requests=15,
        window_seconds=60,
        detail="Terlalu banyak permintaan aktivasi. Coba lagi 1 menit.",
    )
    fail_key = f"{client_ip}:{req.nik}"
    ensure_not_rate_limited(
        "activate_fail",
        fail_key,
        max_requests=5,
        window_seconds=300,
        detail="Terlalu banyak percobaan aktivasi gagal untuk NIK ini. Coba lagi 5 menit.",
    )

    voter = crud_voter.get_voter_by_nik(db, nik=req.nik)
    if not voter:
        record_rate_limit_hit("activate_fail", fail_key, window_seconds=300)
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"NIK '{req.nik}' tidak ditemukan di DPT. Pastikan data Anda terdaftar di panitia.",
        )

    if voter.status == VoterStatus.blocked:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akun DPT Anda diblokir oleh panitia dan tidak dapat diaktifkan.",
        )

    if voter.user_id is not None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Akun untuk NIK {req.nik} sudah pernah diaktifkan. Silakan langsung login.",
        )

    def _normalize(value: str) -> str:
        return " ".join((value or "").lower().split())

    if _normalize(req.full_name) != _normalize(voter.full_name):
        record_rate_limit_hit("activate_fail", fail_key, window_seconds=300)
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Nama lengkap tidak cocok dengan data DPT. Periksa kembali atau hubungi panitia pemilihan.",
        )

    clear_rate_limit("activate_fail", fail_key)

    try:
        voter_role = db.query(Role).filter(Role.name == "voter").first()
        if not voter_role:
            voter_role = Role(name="voter")
            db.add(voter_role)
            db.flush()

        new_user = UserModel(
            role_id=voter_role.id,
            username=req.nik,
            email=f"{req.nik}@warga.desa.id",
            password_hash=get_password_hash(req.password),
            status=UserStatus.active,
        )
        db.add(new_user)
        db.flush()

        voter.user_id = new_user.id
        voter.status = VoterStatus.active
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Akun untuk NIK ini baru saja diaktifkan atau username bentrok. Silakan login atau hubungi panitia.",
        )
    db.refresh(voter)

    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=new_user.id,
            action="VOTER_ACCOUNT_ACTIVATED",
            entity_type="Voter",
            entity_id=voter.id,
        ),
    )

    access_token_expires = timedelta(minutes=settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES)
    token = create_access_token(
        data={"sub": new_user.username, "role_id": new_user.role_id},
        expires_delta=access_token_expires,
    )

    return {
        "message": "Akun berhasil diaktifkan! Silakan lanjutkan dengan mendaftarkan biometrik wajah Anda.",
        "access_token": token,
        "token_type": "bearer",
        "nik": voter.nik,
        "full_name": voter.full_name,
        "face_verified": voter.face_verified,
    }


# -------------------------------------------------------------
# 3. BIOMETRIC FACE REGISTRATION & VERIFICATION (+ LIVENESS)
# -------------------------------------------------------------


def _extract_face_with_liveness(
    *,
    user_id: int,
    face_image_base64: Optional[str],
    liveness_frames: Optional[List[str]],
    challenge_token: Optional[str],
) -> tuple[str, dict]:
    """Ekstrak embedding wajah sekaligus menegakkan uji keaktifan (anti-foto / layar HP)."""
    frames = [f for f in (liveness_frames or []) if f]
    if settings.REQUIRE_ACTIVE_LIVENESS:
        if len(frames) < 2:
            raise ValueError(
                "Diperlukan rangkaian video/frame wajah langsung (minimal 2 pose) untuk mencegah pemalsuan foto/layar HP."
            )
        challenge_type = verify_liveness_challenge(challenge_token, user_id=user_id, consume=True)
        emb_json, _, liveness_meta = face_service.extract_verified_liveness_embedding(
            frames, challenge_type=challenge_type
        )
        return emb_json, liveness_meta

    if len(frames) >= 2:
        c_type = (
            verify_liveness_challenge(challenge_token, user_id=user_id, consume=True)
            if challenge_token
            else None
        )
        emb_json, _, liveness_meta = face_service.extract_verified_liveness_embedding(
            frames, challenge_type=c_type
        )
        return emb_json, liveness_meta

    single_img = face_image_base64 or (frames[0] if frames else "")
    if not single_img:
        raise ValueError("Gambar wajah tidak boleh kosong.")
    emb_json, _ = face_service.extract_face_embedding(single_img)
    return emb_json, {"mode": "single_frame"}


@router.get("/liveness-challenge")
def get_liveness_challenge(
    request: Request,
    current_user: UserModel = Depends(get_current_user),
):
    """Berikan instruksi gerakan acak & token berbatas waktu untuk anti-spoofing kamera."""
    check_rate_limit(
        "liveness_challenge",
        f"{current_user.id}:{get_client_ip(request)}",
        max_requests=30,
        window_seconds=60,
        detail="Terlalu banyak permintaan tantangan liveness. Tunggu sebentar.",
    )
    return create_liveness_challenge(current_user.id)


@router.post("/enroll-face")
def enroll_voter_face(
    req: VoterEnrollFaceRequest,
    request: Request,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user),
):
    """Warga mendaftarkan foto wajahnya sendiri dari kamera smartphone."""
    check_rate_limit(
        "enroll_face",
        f"{current_user.id}:{get_client_ip(request)}",
        max_requests=10,
        window_seconds=60,
        detail="Terlalu banyak percobaan pendaftaran wajah. Tunggu 1 menit.",
    )
    voter = crud_voter.get_voter_by_user_id(db, user_id=current_user.id)
    if not voter:
        raise HTTPException(status_code=404, detail="Profil pemilih tidak ditemukan.")

    if voter.status == VoterStatus.blocked:
        raise HTTPException(status_code=403, detail="Akun pemilih Anda diblokir oleh panitia.")

    if face_service.is_current_embedding(voter.face_embedding) and voter.face_verified:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Biometrik wajah Anda sudah terdaftar. Hubungi panitia jika perlu pendaftaran ulang.",
        )

    try:
        face_embedding_json, liveness_meta = _extract_face_with_liveness(
            user_id=current_user.id,
            face_image_base64=req.face_image_base64,
            liveness_frames=req.liveness_frames,
            challenge_token=req.challenge_token,
        )
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Gagal memproses foto wajah: {str(e)}",
        )

    voter.face_embedding = encrypt_face_embedding(face_embedding_json)
    voter.face_verified = True
    voter.face_verified_at = None
    voter.status = VoterStatus.verified

    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=current_user.id,
            action="VOTER_FACE_SELF_ENROLLED",
            entity_type="Voter",
            entity_id=voter.id,
            metadata_info={"nik": voter.nik, "full_name": voter.full_name, "liveness": liveness_meta},
        ),
    )
    db.commit()

    return {
        "message": "Biometrik wajah berhasil didaftarkan! Anda sekarang memiliki akses penuh ke bilik suara.",
        "face_verified": True,
        "status": voter.status,
    }


class FaceVerificationRequest(BaseModel):
    face_image_base64: Optional[str] = None
    liveness_frames: Optional[List[str]] = None
    challenge_token: Optional[str] = None

    @field_validator("face_image_base64")
    @classmethod
    def image_size_limit(cls, value: Optional[str]) -> Optional[str]:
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


class FaceVerificationResponse(BaseModel):
    match: bool
    similarity_score: float


@router.post("/verify-face", response_model=FaceVerificationResponse)
def verify_face(
    req: FaceVerificationRequest,
    request: Request,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user),
):
    """Verifikasi wajah + liveness sebelum masuk bilik suara."""
    check_rate_limit(
        "verify_face",
        f"{current_user.id}:{get_client_ip(request)}",
        max_requests=10,
        window_seconds=60,
        detail="Terlalu banyak percobaan verifikasi wajah. Silakan tunggu 1 menit.",
    )
    voter = crud_voter.get_voter_by_user_id(db, user_id=current_user.id)
    if not voter:
        raise HTTPException(status_code=404, detail="Profil pemilih tidak ditemukan.")

    if voter.status == VoterStatus.blocked:
        raise HTTPException(status_code=403, detail="Akun pemilih Anda diblokir oleh panitia.")

    if not voter.face_embedding:
        raise HTTPException(
            status_code=400,
            detail="Wajah Anda belum terdaftar. Silakan lakukan pendaftaran wajah terlebih dahulu.",
        )

    if not face_service.is_current_embedding(voter.face_embedding):
        voter.face_embedding = None
        voter.face_verified = False
        voter.face_verified_at = None
        db.commit()
        raise HTTPException(
            status_code=400,
            detail=(
                "Data biometrik wajah Anda memakai format lama dan tidak kompatibel. "
                "Silakan daftarkan ulang wajah Anda dari Beranda."
            ),
        )

    try:
        new_embedding, liveness_meta = _extract_face_with_liveness(
            user_id=current_user.id,
            face_image_base64=req.face_image_base64,
            liveness_frames=req.liveness_frames,
            challenge_token=req.challenge_token,
        )
        score = face_service.calculate_similarity(voter.face_embedding, new_embedding)
        match = score >= settings.FACE_MATCH_THRESHOLD
    except ValueError as ve:
        raise HTTPException(status_code=400, detail=str(ve))
    except Exception as e:
        raise HTTPException(status_code=400, detail=f"Gagal memverifikasi wajah: {str(e)}")

    if match:
        voter.face_verified = True
        voter.face_verified_at = _utc_naive_now()
        crud_audit.create_audit_log(
            db,
            AuditLogCreate(
                user_id=current_user.id,
                action="FACE_VERIFICATION_SUCCESS",
                entity_type="Voter",
                entity_id=voter.id,
                metadata_info={"similarity": round(score, 4), "liveness": liveness_meta},
            ),
        )
        db.commit()
    else:
        voter.face_verified_at = None
        crud_audit.create_audit_log(
            db,
            AuditLogCreate(
                user_id=current_user.id,
                action="FACE_VERIFICATION_FAILED",
                entity_type="Voter",
                entity_id=voter.id,
                metadata_info={"similarity": round(score, 4), "liveness": liveness_meta},
            ),
        )
        db.commit()

    return FaceVerificationResponse(match=match, similarity_score=score)


# -------------------------------------------------------------
# 4. STANDARD CRUD ENDPOINTS
# -------------------------------------------------------------

@router.get("/me", response_model=Voter)
def read_voter_me(
    election_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_user),
):
    voter = crud_voter.get_voter_by_user_id(db, user_id=current_user.id)
    if not voter:
        raise HTTPException(status_code=404, detail="Profil pemilih tidak ditemukan.")
    dto = Voter.model_validate(voter)
    # Anggap belum terdaftar jika embedding lama/invalid agar user langsung diarahkan re-enroll.
    if dto.face_verified and not face_service.is_current_embedding(voter.face_embedding):
        dto.face_verified = False
    target_election_id = _resolve_target_election_id(db, election_id)
    if target_election_id is not None:
        dto.has_voted = (
            db.query(VoterParticipation.id)
            .filter(
                VoterParticipation.election_id == target_election_id,
                VoterParticipation.voter_id == voter.id,
            )
            .first()
            is not None
        )
    else:
        dto.has_voted = False
    return dto


def _resolve_target_election_id(db: Session, election_id: Optional[int]) -> Optional[int]:
    if election_id is not None:
        return election_id
    active = (
        db.query(Election)
        .filter(Election.status == ElectionStatus.active)
        .order_by(Election.id.desc())
        .first()
    )
    if active:
        return active.id
    latest = db.query(Election).order_by(Election.id.desc()).first()
    return latest.id if latest else None


@router.get("/", response_model=List[Voter])
def read_voters(
    response: Response,
    skip: int = Query(0, ge=0),
    limit: int = Query(500, ge=1, le=5000),
    search: Optional[str] = Query(None),
    election_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    total = crud_voter.count_voters(db, search=search)
    response.headers["X-Total-Count"] = str(total)
    voters = crud_voter.get_voters(db, skip=skip, limit=limit, search=search)

    target_election_id = _resolve_target_election_id(db, election_id)
    voted_ids: set[int] = set()
    if target_election_id is not None and voters:
        voter_ids = [v.id for v in voters]
        voted_ids = {
            row[0]
            for row in db.query(VoterParticipation.voter_id)
            .filter(
                VoterParticipation.election_id == target_election_id,
                VoterParticipation.voter_id.in_(voter_ids),
            )
            .all()
        }

    # Kembalikan schema tanpa memutasi status DB permanen; tampilkan partisipasi sesi target.
    result: List[Voter] = []
    for v in voters:
        dto = Voter.model_validate(v)
        if target_election_id is not None:
            dto.has_voted = v.id in voted_ids
        result.append(dto)
    return result


@router.get("/{voter_id}", response_model=Voter)
def read_voter(
    voter_id: int,
    election_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    voter = crud_voter.get_voter(db, voter_id=voter_id)
    if not voter:
        raise HTTPException(status_code=404, detail="Voter not found")
    dto = Voter.model_validate(voter)
    target_election_id = _resolve_target_election_id(db, election_id)
    if target_election_id is not None:
        dto.has_voted = (
            db.query(VoterParticipation.id)
            .filter(
                VoterParticipation.election_id == target_election_id,
                VoterParticipation.voter_id == voter.id,
            )
            .first()
            is not None
        )
    else:
        dto.has_voted = False
    return dto


@router.post("/{voter_id}/reset-face")
def reset_voter_face(
    voter_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Panitia mereset biometrik wajah pemilih."""
    voter = crud_voter.get_voter(db, voter_id=voter_id)
    if not voter:
        raise HTTPException(status_code=404, detail="Pemilih tidak ditemukan.")

    voter.face_embedding = None
    voter.face_verified = False
    voter.face_verified_at = None
    if voter.status == VoterStatus.verified:
        voter.status = VoterStatus.active if voter.user_id else VoterStatus.pending
    db.commit()

    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=current_user.id,
            action="VOTER_FACE_RESET_BY_ADMIN",
            entity_type="Voter",
            entity_id=voter.id,
        ),
    )

    return {
        "success": True,
        "message": "Biometrik wajah berhasil direset. Pemilih dapat merekam wajah ulang dari aplikasi mobile.",
    }


class ResetPasswordRequest(BaseModel):
    new_password: str

    @field_validator("new_password")
    @classmethod
    def password_strength(cls, value: str) -> str:
        if len(value or "") < 8:
            raise ValueError("Kata sandi baru minimal 8 karakter.")
        if len((value or "").encode("utf-8")) > 72:
            raise ValueError("Kata sandi baru maksimal 72 byte.")
        return value


@router.post("/{voter_id}/reset-password")
def reset_voter_password(
    voter_id: int,
    req: ResetPasswordRequest,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    """Panitia mengatur ulang kata sandi pemilih yang lupa sandi."""
    voter = crud_voter.get_voter(db, voter_id=voter_id)
    if not voter:
        raise HTTPException(status_code=404, detail="Pemilih tidak ditemukan.")
    if not voter.user_id or not voter.user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Akun mobile pemilih ini belum diaktifkan. Warga dapat langsung membuat sandi baru di aplikasi.",
        )

    voter.user.password_hash = get_password_hash(req.new_password)
    db.commit()

    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=current_user.id,
            action="VOTER_PASSWORD_RESET_BY_ADMIN",
            entity_type="Voter",
            entity_id=voter.id,
            metadata_info={"nik": voter.nik},
        ),
    )

    return {
        "success": True,
        "message": f"Kata sandi untuk {voter.full_name} berhasil diperbarui.",
    }


@router.put("/{voter_id}", response_model=Voter)
def update_voter(
    voter_id: int,
    voter_in: VoterUpdate,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    db_voter = crud_voter.get_voter(db, voter_id=voter_id)
    if not db_voter:
        raise HTTPException(status_code=404, detail="Voter not found")

    identity_changed = (
        (voter_in.nik is not None and voter_in.nik != db_voter.nik)
        or (voter_in.full_name is not None and voter_in.full_name.strip() != db_voter.full_name)
    )

    if voter_in.nik is not None and voter_in.nik != db_voter.nik:
        if db_voter.user_id is not None:
            raise HTTPException(
                status_code=409,
                detail="NIK tidak dapat diubah setelah akun mobile diaktifkan.",
            )
        existing = crud_voter.get_voter_by_nik(db, nik=voter_in.nik)
        if existing and existing.id != db_voter.id:
            raise HTTPException(
                status_code=409,
                detail=f"NIK {voter_in.nik} sudah dipakai pemilih lain.",
            )

    if (db_voter.has_voted or crud_voter.has_any_participation(db, db_voter.id)) and identity_changed:
        raise HTTPException(
            status_code=409,
            detail="Identitas pemilih yang sudah memberikan suara tidak dapat diubah demi integritas pemilu.",
        )

    if voter_in.status == VoterStatus.verified and not (db_voter.face_verified and db_voter.face_embedding):
        raise HTTPException(
            status_code=400,
            detail="Tidak dapat menandai 'verified' sebelum pemilih merekam biometrik wajah.",
        )

    if voter_in.status is not None and voter_in.status != db_voter.status:
        if voter_in.status == VoterStatus.blocked:
            db_voter.face_verified_at = None
            if db_voter.user:
                db_voter.user.status = UserStatus.suspended
        elif db_voter.status == VoterStatus.blocked and db_voter.user:
            db_voter.user.status = UserStatus.active

    updated = crud_voter.update_voter(db=db, db_voter=db_voter, voter_update=voter_in)
    crud_audit.create_audit_log(
        db,
        AuditLogCreate(
            user_id=current_user.id,
            action="VOTER_UPDATED",
            entity_type="Voter",
            entity_id=updated.id,
        ),
    )
    return updated


@router.delete("/{voter_id}")
def delete_voter(
    voter_id: int,
    db: Session = Depends(get_db),
    current_user: UserModel = Depends(get_current_admin),
):
    try:
        voter = crud_voter.get_voter(db, voter_id=voter_id)
        if not voter:
            raise HTTPException(status_code=404, detail="Pemilih tidak ditemukan.")
        if voter.has_voted or crud_voter.has_any_participation(db, voter_id):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Pemilih sudah memberikan suara. Data tidak boleh dihapus demi integritas pemilihan.",
            )

        deleted = crud_voter.delete_voter(db=db, voter_id=voter_id)
        if not deleted:
            raise HTTPException(status_code=404, detail="Pemilih tidak ditemukan.")

        crud_audit.create_audit_log(
            db,
            AuditLogCreate(
                user_id=current_user.id,
                action="VOTER_DELETED",
                entity_type="Voter",
                entity_id=voter_id,
            ),
        )
        return {"success": True, "message": "Data DPT pemilih berhasil dihapus dari sistem."}
    except HTTPException:
        db.rollback()
        raise
    except ValueError as e:
        db.rollback()
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(e))
    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Gagal menghapus pemilih: {str(e)}")
