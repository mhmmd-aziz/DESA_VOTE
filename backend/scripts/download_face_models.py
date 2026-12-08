"""Pra-unduh model pengenalan wajah YuNet + SFace.

Jalankan sekali setelah instalasi dependensi:

    python scripts/download_face_models.py

Model disimpan di folder ``backend/models`` (dapat diubah lewat FACE_MODEL_DIR).
Tanpa model ini, endpoint enroll-face/verify-face akan menolak permintaan
dengan pesan bahwa model belum tersedia.
"""

from pathlib import Path
import sys

# Agar import app.* bekerja saat dijalankan dari folder backend.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.services.face_service import ensure_face_models  # noqa: E402


def main() -> None:
    print("Mengunduh/memuat model YuNet & SFace...")
    ensure_face_models()
    print("Model wajah siap digunakan.")


if __name__ == "__main__":
    main()
