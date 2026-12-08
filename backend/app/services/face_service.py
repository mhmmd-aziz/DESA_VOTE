"""Layanan pengenalan wajah.

Implementasi ini memakai dua model ONNX resmi dari OpenCV Zoo:

* ``face_detection_yunet_2023mar.onnx`` (YuNet) untuk deteksi wajah.
* ``face_recognition_sface_2021dec.onnx`` (SFace) untuk ekstraksi embedding.

Keduanya adalah model pengenalan wajah sungguhan (bukan segmentasi warna
kulit), sehingga dua orang berbeda tidak akan dianggap sama hanya karena
memiliki warna kulit serupa.

Catatan keamanan: verifikasi mendukung uji keaktifan aktif multi-frame
(tantangan gerak kepala 3D + deteksi bingkai layar ponsel/foto datar) serta
validasi kualitas gambar (ketajaman, pencahayaan, ukuran & jarak wajah).
"""

import base64
import json
import logging
import threading
from pathlib import Path
from urllib.request import urlopen

import cv2
import numpy as np

from app.core.config import settings
from app.utils.security import decrypt_face_embedding

logger = logging.getLogger(__name__)

# Versi format embedding. Embedding lama (format list) tidak kompatibel dan
# harus didaftarkan ulang agar tidak menghasilkan kecocokan palsu.
FACE_MODEL_VERSION = "sface_v1"

_YUNET_FILENAME = "face_detection_yunet_2023mar.onnx"
_SFACE_FILENAME = "face_recognition_sface_2021dec.onnx"

_YUNET_URL = (
    "https://media.githubusercontent.com/media/opencv/opencv_zoo/main/"
    "models/face_detection_yunet/face_detection_yunet_2023mar.onnx"
)
_SFACE_URL = (
    "https://media.githubusercontent.com/media/opencv/opencv_zoo/main/"
    "models/face_recognition_sface/face_recognition_sface_2021dec.onnx"
)

# Ukuran minimum untuk memastikan yang terunduh adalah model ONNX asli,
# bukan pointer Git LFS (~130 byte).
_MODEL_MIN_BYTES = {
    _YUNET_FILENAME: 200_000,
    _SFACE_FILENAME: 30_000_000,
}

_MODEL_LOCK = threading.Lock()
_detector: "cv2.FaceDetectorYN | None" = None
_recognizer: "cv2.FaceRecognizerSF | None" = None


def _model_dir() -> Path:
    base = Path(settings.FACE_MODEL_DIR)
    if not base.is_absolute():
        # backend/app/services/face_service.py -> backend/
        base = Path(__file__).resolve().parents[2] / base
    base.mkdir(parents=True, exist_ok=True)
    return base


def _download_model(filename: str, url: str) -> str:
    path = _model_dir() / filename
    min_bytes = _MODEL_MIN_BYTES.get(filename, 1024)
    if path.exists() and path.stat().st_size >= min_bytes:
        return str(path)

    # Hapus file lama yang tidak valid (mis. pointer Git LFS).
    if path.exists() and path.stat().st_size < min_bytes:
        path.unlink(missing_ok=True)

    tmp_path = path.with_suffix(path.suffix + ".part")
    try:
        logger.info("Mengunduh model wajah %s ...", filename)
        with urlopen(url, timeout=120) as response, open(tmp_path, "wb") as handle:
            while True:
                chunk = response.read(1024 * 256)
                if not chunk:
                    break
                handle.write(chunk)
        if tmp_path.stat().st_size < min_bytes:
            raise RuntimeError("File model tidak lengkap/tidak valid")
        tmp_path.replace(path)
    except Exception as exc:  # noqa: BLE001
        tmp_path.unlink(missing_ok=True)
        raise ValueError(
            "Model pengenalan wajah belum tersedia di server. "
            "Hubungi administrator untuk mengunduh model YuNet & SFace."
        ) from exc

    return str(path)


def _get_models():
    """Muat model sekali saja (lazy + thread-safe)."""
    global _detector, _recognizer
    if _detector is not None and _recognizer is not None:
        return _detector, _recognizer

    with _MODEL_LOCK:
        if _detector is not None and _recognizer is not None:
            return _detector, _recognizer

        yunet_path = _download_model(_YUNET_FILENAME, _YUNET_URL)
        sface_path = _download_model(_SFACE_FILENAME, _SFACE_URL)

        try:
            detector = cv2.FaceDetectorYN.create(
                yunet_path, "", (320, 320), 0.7, 0.3, 5000
            )
            recognizer = cv2.FaceRecognizerSF.create(sface_path, "")
        except AttributeError as exc:
            raise ValueError(
                "Versi OpenCV di server tidak mendukung FaceDetectorYN/SFace. "
                "Perbarui opencv-python-headless ke versi 4.8 atau lebih baru."
            ) from exc
        except Exception as exc:  # noqa: BLE001
            raise ValueError(f"Gagal memuat model pengenalan wajah: {exc}") from exc

        _detector, _recognizer = detector, recognizer
        return _detector, _recognizer


def ensure_face_models() -> None:
    """Unduh & muat model wajah lebih awal (dipakai skrip setup/startup)."""
    _get_models()


def decode_image_from_base64(b64_string: str) -> np.ndarray:
    """Decode base64 (dengan/tanpa prefix data URL) menjadi gambar BGR OpenCV."""
    if not b64_string or not isinstance(b64_string, str):
        raise ValueError("Gambar wajah tidak boleh kosong.")

    if "," in b64_string:
        b64_string = b64_string.split(",", 1)[1]

    try:
        img_bytes = base64.b64decode(b64_string, validate=False)
    except Exception as exc:  # noqa: BLE001
        raise ValueError("Format base64 gambar tidak valid.") from exc

    np_arr = np.frombuffer(img_bytes, dtype=np.uint8)
    image = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
    if image is None:
        raise ValueError("Format gambar tidak valid atau tidak dapat dibaca.")
    return image


def _detect_single_face(img: np.ndarray) -> np.ndarray:
    """Deteksi tepat satu wajah yang layak dan kembalikan baris face YuNet."""
    detector, _ = _get_models()
    height, width = img.shape[:2]

    if height < 80 or width < 80:
        raise ValueError(
            "Resolusi gambar terlalu kecil. Mohon gunakan foto minimal 100x100 piksel."
        )

    detector.setInputSize((width, height))
    _, faces = detector.detect(img)

    if faces is None or len(faces) == 0:
        raise ValueError(
            "Wajah tidak terdeteksi. Pastikan wajah menghadap kamera, "
            "tidak tertutup masker/kacamata gelap, dan pencahayaan cukup."
        )

    candidates = [face for face in faces if float(face[14]) >= 0.7]
    if not candidates:
        raise ValueError(
            "Wajah terdeteksi tetapi tingkat keyakinan terlalu rendah. "
            "Silakan ambil foto ulang dengan pencahayaan yang lebih baik."
        )

    candidates.sort(key=lambda face: float(face[14]), reverse=True)
    primary = candidates[0]

    # Tolak bila ada wajah kedua yang cukup besar (kemungkinan orang lain ikut terfoto).
    if len(candidates) > 1:
        second = candidates[1]
        second_area = float(second[2]) * float(second[3])
        if second_area >= 0.10 * width * height:
            raise ValueError(
                "Terdeteksi lebih dari satu wajah. Pastikan hanya wajah Anda "
                "yang berada di dalam bingkai kamera."
            )

    x, y, face_w, face_h = (float(v) for v in primary[:4])
    if face_w < 60 or face_h < 60:
        raise ValueError(
            "Wajah terlalu kecil dalam foto. Dekatkan wajah ke kamera dan ambil ulang."
        )
    if face_w * face_h < 0.02 * width * height:
        raise ValueError(
            "Wajah terlalu kecil dalam bingkai. Dekatkan wajah ke kamera."
        )

    # Validasi landmark YuNet (mata kanan, mata kiri, ujung hidung) agar foto
    # ekstrem menyamping atau objek acak tidak dipaksakan sebagai wajah sah.
    re_x, re_y, le_x, le_y, nose_x, nose_y = (float(v) for v in primary[4:10])
    eye_dist = float(np.hypot(le_x - re_x, le_y - re_y))
    if eye_dist < 0.18 * face_w:
        raise ValueError(
            "Hadapkan wajah lurus ke depan kamera agar kedua mata terlihat jelas."
        )
    eye_mid_y = (re_y + le_y) / 2.0
    if nose_y <= eye_mid_y or nose_x < x or nose_x > (x + face_w):
        raise ValueError(
            "Posisi wajah tidak menghadap kamera dengan benar. Mohon ambil foto ulang."
        )

    x1 = max(0, int(x))
    y1 = max(0, int(y))
    x2 = min(width, int(x + face_w))
    y2 = min(height, int(y + face_h))
    face_crop = img[y1:y2, x1:x2]
    if face_crop.size == 0:
        raise ValueError("Gagal memotong area wajah. Silakan ambil foto ulang.")

    gray_crop = cv2.cvtColor(face_crop, cv2.COLOR_BGR2GRAY)

    # Kualitas: foto blur / terlalu gelap / terlalu terang ditolak.
    sharpness = float(cv2.Laplacian(gray_crop, cv2.CV_64F).var())
    if sharpness < 15.0:
        raise ValueError(
            "Foto wajah terlalu blur. Tahan kamera dengan stabil dan ambil ulang."
        )

    brightness = float(gray_crop.mean())
    if brightness < 30.0:
        raise ValueError(
            "Foto terlalu gelap. Cari tempat dengan pencahayaan yang lebih terang."
        )
    if brightness > 235.0:
        raise ValueError(
            "Foto terlalu terang/overexposed. Hindari cahaya langsung ke wajah."
        )

    _check_anti_screen_spoof(img, primary)
    return primary


def _detect_screen_bezel_spoof(img: np.ndarray, face: np.ndarray) -> None:
    """Tolak jika wajah berada di dalam bingkai persegi panjang layar HP yang menyala."""
    height, width = img.shape[:2]
    img_area = float(width * height)
    x, y, face_w, face_h = (float(v) for v in face[:4])
    face_cx = x + face_w / 2.0
    face_cy = y + face_h / 2.0
    face_area = face_w * face_h

    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    blurred = cv2.GaussianBlur(gray, (5, 5), 0)
    edges = cv2.Canny(blurred, 50, 140)
    dilated = cv2.dilate(edges, np.ones((3, 3), np.uint8), iterations=1)
    contours, _ = cv2.findContours(dilated, cv2.RETR_LIST, cv2.CHAIN_APPROX_SIMPLE)

    for cnt in contours:
        c_area = float(cv2.contourArea(cnt))
        if c_area < max(0.15 * img_area, 1.25 * face_area) or c_area > 0.90 * img_area:
            continue
        bx, by, bw, bh = cv2.boundingRect(cnt)
        if bw > 0.95 * width and bh > 0.95 * height:
            continue

        peri = cv2.arcLength(cnt, True)
        if peri <= 0:
            continue
        approx = cv2.approxPolyDP(cnt, 0.03 * peri, True)
        if len(approx) != 4 or not cv2.isContourConvex(approx):
            continue

        rect = cv2.minAreaRect(cnt)
        rect_area = float(rect[1][0] * rect[1][1])
        if rect_area <= 0 or (c_area / rect_area) < 0.85:
            continue

        if cv2.pointPolygonTest(approx, (face_cx, face_cy), False) <= 0:
            continue

        quad_mask = np.zeros((height, width), dtype=np.uint8)
        cv2.drawContours(quad_mask, [approx], -1, 255, thickness=-1)

        k_in = np.ones((19, 19), np.uint8)
        k_out = np.ones((27, 27), np.uint8)
        inner_core = cv2.erode(quad_mask, k_in)
        outer_dilated = cv2.dilate(quad_mask, k_out)
        inner_ring = cv2.subtract(quad_mask, inner_core)
        outer_ring = cv2.subtract(outer_dilated, quad_mask)

        # Kecualikan area wajah agar kulit wajah tidak memengaruhi perbandingan halo layar.
        x1, y1 = max(0, int(x)), max(0, int(y))
        x2, y2 = min(width, int(x + face_w)), min(height, int(y + face_h))
        inner_ring[y1:y2, x1:x2] = 0

        inner_pixels = gray[inner_ring > 0]
        outer_pixels = gray[outer_ring > 0]
        if inner_pixels.size < 120 or outer_pixels.size < 120:
            continue

        # Layar ponsel yang menyala selalu jauh lebih terang di dalam bezel dibanding luar bezel.
        if (float(inner_pixels.mean()) - float(outer_pixels.mean())) >= 22.0 and float(outer_pixels.std()) < 60.0:
            raise ValueError(
                "Terdeteksi bingkai layar ponsel atau foto di depan kamera. "
                "Hadapkan wajah asli Anda secara langsung."
            )


def _detect_screen_moire(img: np.ndarray, face: np.ndarray) -> None:
    """Deteksi puncak spektrum periodik (pola Moire/grid piksel LCD tajam)."""
    height, width = img.shape[:2]
    x, y, face_w, face_h = (float(v) for v in face[:4])
    pad_x = int(face_w * 0.15)
    pad_y = int(face_h * 0.15)
    x1 = max(0, int(x) - pad_x)
    y1 = max(0, int(y) - pad_y)
    x2 = min(width, int(x + face_w) + pad_x)
    y2 = min(height, int(y + face_h) + pad_y)
    roi = img[y1:y2, x1:x2]
    if roi.size == 0 or min(roi.shape[:2]) < 64:
        return

    gray_roi = cv2.resize(cv2.cvtColor(roi, cv2.COLOR_BGR2GRAY), (256, 256)).astype(np.float32)
    gray_roi -= float(gray_roi.mean())
    window = np.outer(np.hanning(256), np.hanning(256)).astype(np.float32)
    f_shift = np.fft.fftshift(np.fft.fft2(gray_roi * window))
    mag = np.abs(f_shift)

    yy, xx = np.ogrid[:256, :256]
    cy, cx = 128, 128
    dist = np.sqrt((yy - cy) ** 2 + (xx - cx) ** 2)
    # Abaikan garis sumbu utama agar tepi JPEG/bangunan alami tidak memicu false positive.
    annulus = (dist >= 26) & (dist <= 105) & (np.abs(yy - cy) > 5) & (np.abs(xx - cx) > 5)
    band = mag[annulus]
    if band.size < 100:
        return

    med = float(np.median(band))
    p99 = float(np.percentile(band, 99.5))
    peak = float(np.max(band))
    if med > 0 and (peak / med) > 48.0 and (peak / max(p99, 1e-6)) > 3.2:
        raise ValueError(
            "Terdeteksi pola piksel layar (Moire) di depan kamera. "
            "Gunakan wajah asli secara langsung, bukan foto dari layar HP."
        )


def _check_anti_screen_spoof(img: np.ndarray, face: np.ndarray) -> None:
    """Gabungan pemeriksaan anti-spoofing layar HP & foto menempel."""
    height, width = img.shape[:2]
    face_w, face_h = float(face[2]), float(face[3])
    img_area = float(width * height)
    if (face_w * face_h) > 0.72 * img_area or face_w > 0.90 * width or face_h > 0.92 * height:
        raise ValueError(
            "Wajah terlalu dekat atau menempel ke kamera. Beri jarak ±30–50 cm agar wajah & latar terlihat jelas."
        )
    _detect_screen_bezel_spoof(img, face)
    _detect_screen_moire(img, face)


def _compute_pose_metrics(face: np.ndarray) -> dict[str, float]:
    """Hitung rasio 3D hidung-terhadap-mata (yaw & pitch) dari 5 landmark YuNet."""
    re_x, re_y, le_x, le_y, nose_x, nose_y, rm_x, rm_y, lm_x, lm_y = (
        float(v) for v in face[4:14]
    )
    eye_mid_x = (re_x + le_x) / 2.0
    eye_mid_y = (re_y + le_y) / 2.0
    eye_dist = max(1.0, float(np.hypot(le_x - re_x, le_y - re_y)))
    mouth_mid_y = (rm_y + lm_y) / 2.0
    v_span = max(1.0, mouth_mid_y - eye_mid_y)
    return {
        "yaw": (nose_x - eye_mid_x) / eye_dist,
        "pitch": (nose_y - eye_mid_y) / v_span,
        "eye_dist": eye_dist,
    }


def _extract_embedding_from_face(img: np.ndarray, face: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    _, recognizer = _get_models()
    try:
        aligned = recognizer.alignCrop(img, face)
        feature = recognizer.feature(aligned)
    except Exception as exc:  # noqa: BLE001
        raise ValueError(f"Gagal mengekstraksi biometrik wajah: {exc}") from exc

    vector = np.asarray(feature, dtype=np.float32).flatten()
    norm = float(np.linalg.norm(vector))
    if vector.size == 0 or norm == 0.0:
        raise ValueError("Gagal mengekstraksi biometrik wajah. Silakan ambil foto ulang.")
    return vector / norm, aligned


def _serialize_embedding(vector: np.ndarray, aligned: np.ndarray) -> tuple[str, str]:
    embedding_json = json.dumps(
        {
            "v": FACE_MODEL_VERSION,
            "vec": [round(float(value), 6) for value in vector.tolist()],
        }
    )
    aligned_preview = cv2.resize(aligned, (160, 160))
    ok, buffer = cv2.imencode(".jpg", aligned_preview)
    if not ok:
        raise ValueError("Gagal menyiapkan pratinjau wajah.")
    cropped_b64 = "data:image/jpeg;base64," + base64.b64encode(buffer).decode("utf-8")
    return embedding_json, cropped_b64


def extract_face_embedding(image_input: str | np.ndarray) -> tuple[str, str]:
    """Validasi wajah tunggal dan ekstrak embedding SFace 128 dimensi.

    Returns:
        (embedding_json, cropped_face_base64)
    """
    img = decode_image_from_base64(image_input) if isinstance(image_input, str) else image_input
    if img is None or not isinstance(img, np.ndarray) or img.ndim != 3:
        raise ValueError("Gambar wajah tidak valid.")

    face = _detect_single_face(img)
    vector, aligned = _extract_embedding_from_face(img, face)
    return _serialize_embedding(vector, aligned)


def extract_verified_liveness_embedding(
    frames_b64: list[str],
    challenge_type: str | None = None,
) -> tuple[str, str, dict]:
    """Validasi keaktifan multi-frame (anti-foto / anti-layar HP) lalu ekstrak embedding.

    Memeriksa perubahan gerak kepala 3D nyata (paralaks hidung-mata) agar foto
    statis maupun layar ponsel yang digeser/dimiringkan tetap tertolak.
    """
    if not frames_b64 or len(frames_b64) < 2:
        raise ValueError(
            "Diperlukan rangkaian video/frame wajah langsung untuk verifikasi keaktifan (liveness)."
        )
    if len(frames_b64) > 10:
        raise ValueError("Jumlah frame liveness melebihi batas (maksimal 10).")

    decoded_imgs: list[np.ndarray] = []
    faces: list[np.ndarray] = []
    poses: list[dict[str, float]] = []
    crops_gray: list[np.ndarray] = []
    thumbs_gray: list[np.ndarray] = []

    for frame_b64 in frames_b64:
        img = decode_image_from_base64(frame_b64)
        face = _detect_single_face(img)
        pose = _compute_pose_metrics(face)
        _, aligned = _extract_embedding_from_face(img, face)
        decoded_imgs.append(img)
        faces.append(face)
        poses.append(pose)
        crops_gray.append(cv2.cvtColor(cv2.resize(aligned, (112, 112)), cv2.COLOR_BGR2GRAY))
        thumbs_gray.append(cv2.cvtColor(cv2.resize(img, (120, 120)), cv2.COLOR_BGR2GRAY))

    # Tolak bila semua frame identik atau membeku (foto/tangkapan layar diam).
    max_frame_mad = max(
        float(np.mean(cv2.absdiff(thumbs_gray[i], thumbs_gray[0])))
        for i in range(1, len(thumbs_gray))
    )
    max_crop_mad = max(
        float(np.mean(cv2.absdiff(crops_gray[i], crops_gray[0])))
        for i in range(1, len(crops_gray))
    )
    if max_frame_mad < 1.8 or max_crop_mad < 3.8:
        raise ValueError(
            "Wajah tampak diam/statis seperti foto atau tangkapan layar. "
            "Mohon ikuti gerakan kepala di depan kamera secara langsung."
        )

    frontal_idx = min(
        range(len(poses)),
        key=lambda i: abs(poses[i]["yaw"]) + 0.5 * abs(poses[i]["pitch"] - 0.52),
    )
    if abs(poses[frontal_idx]["yaw"]) > 0.30:
        raise ValueError(
            "Sertakan posisi wajah menghadap LURUS ke kamera terlebih dahulu sebelum menggerakkan kepala."
        )

    yaws = [p["yaw"] for p in poses]
    pitches = [p["pitch"] for p in poses]
    yaw_span = max(yaws) - min(yaws)
    pitch_span = max(pitches) - min(pitches)

    if challenge_type == "turn_head" and yaw_span < settings.FACE_LIVENESS_MIN_YAW_SPAN:
        raise ValueError(
            "Gerakan menoleh tidak terdeteksi (foto/layar HP tidak memiliki kedalaman 3D). "
            "Hadap lurus dulu, lalu palingkan kepala perlahan ke kiri atau kanan."
        )
    if challenge_type == "nod_head" and pitch_span < settings.FACE_LIVENESS_MIN_PITCH_SPAN:
        raise ValueError(
            "Gerakan mengangguk tidak terdeteksi (foto/layar HP tidak memiliki kedalaman 3D). "
            "Hadap lurus dulu, lalu anggukkan kepala naik-turun perlahan."
        )
    if (
        challenge_type is None
        and yaw_span < settings.FACE_LIVENESS_MIN_YAW_SPAN
        and pitch_span < settings.FACE_LIVENESS_MIN_PITCH_SPAN
    ):
        raise ValueError(
            "Gerakan kepala 3D tidak terdeteksi. Pastikan wajah asli bergerak di depan kamera, bukan foto."
        )

    # Pastikan seluruh rangkaian frame adalah orang yang sama (cegah tukar foto di tengah scan).
    peak_idx = max(
        range(len(poses)),
        key=lambda i: (
            abs(poses[i]["yaw"] - poses[frontal_idx]["yaw"])
            + abs(poses[i]["pitch"] - poses[frontal_idx]["pitch"])
        ),
    )
    frontal_vec, frontal_aligned = _extract_embedding_from_face(decoded_imgs[frontal_idx], faces[frontal_idx])
    if peak_idx != frontal_idx:
        peak_vec, _ = _extract_embedding_from_face(decoded_imgs[peak_idx], faces[peak_idx])
        seq_sim = float(np.dot(frontal_vec, peak_vec))
        if seq_sim < 0.38:
            raise ValueError(
                "Wajah berubah selama pemindaian liveness. Pastikan hanya wajah Anda di depan kamera."
            )

    embedding_json, cropped_b64 = _serialize_embedding(frontal_vec, frontal_aligned)
    return embedding_json, cropped_b64, {
        "frames": len(frames_b64),
        "challenge_type": challenge_type,
        "yaw_span": round(yaw_span, 4),
        "pitch_span": round(pitch_span, 4),
    }


def _parse_embedding(embedding_str: str) -> np.ndarray | None:
    plaintext = decrypt_face_embedding(embedding_str)
    if not plaintext:
        return None
    try:
        data = json.loads(plaintext)
    except Exception:  # noqa: BLE001
        return None

    if not isinstance(data, dict) or data.get("v") != FACE_MODEL_VERSION:
        return None

    vector = data.get("vec")
    if not isinstance(vector, list) or not vector:
        return None

    return np.asarray(vector, dtype=np.float32)


def is_current_embedding(embedding_str: str | None) -> bool:
    """True jika embedding memakai model/format yang sedang aktif."""
    if not embedding_str:
        return False
    return _parse_embedding(embedding_str) is not None


def calculate_similarity(embedding_str_1: str, embedding_str_2: str) -> float:
    """Cosine similarity (0..1) antara dua embedding SFace."""
    try:
        vec1 = _parse_embedding(embedding_str_1)
        vec2 = _parse_embedding(embedding_str_2)
        if vec1 is None or vec2 is None:
            return 0.0

        norm1 = float(np.linalg.norm(vec1))
        norm2 = float(np.linalg.norm(vec2))
        if norm1 == 0.0 or norm2 == 0.0:
            return 0.0

        similarity = float(np.dot(vec1, vec2) / (norm1 * norm2))
        return max(0.0, min(1.0, similarity))
    except Exception:  # noqa: BLE001
        return 0.0
