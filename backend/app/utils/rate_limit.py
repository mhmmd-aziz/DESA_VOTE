import threading
import time
from collections import defaultdict, deque

from fastapi import HTTPException, Request, status

_LOCK = threading.Lock()
_BUCKETS: dict[tuple[str, str], deque[float]] = defaultdict(deque)


def get_client_ip(request: Request) -> str:
    """Ambil alamat IP klien secara aman untuk rate limiting & audit."""
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


def ensure_not_rate_limited(
    scope: str,
    key: str,
    max_requests: int,
    window_seconds: int,
    detail: str = "Terlalu banyak percobaan. Silakan tunggu beberapa saat lalu coba lagi.",
) -> None:
    """Pastikan key belum melewati batas percobaan pada window berjalan (tanpa menambah hit)."""
    now = time.monotonic()
    cutoff = now - window_seconds
    bucket_key = (scope, key)
    with _LOCK:
        dq = _BUCKETS[bucket_key]
        while dq and dq[0] < cutoff:
            dq.popleft()
        if len(dq) >= max_requests:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=detail,
            )


def record_rate_limit_hit(scope: str, key: str, window_seconds: int) -> None:
    """Catat satu percobaan pada sliding window."""
    now = time.monotonic()
    cutoff = now - window_seconds
    bucket_key = (scope, key)
    with _LOCK:
        dq = _BUCKETS[bucket_key]
        while dq and dq[0] < cutoff:
            dq.popleft()
        dq.append(now)


def check_rate_limit(
    scope: str,
    key: str,
    max_requests: int,
    window_seconds: int,
    detail: str = "Terlalu banyak percobaan. Silakan tunggu beberapa saat lalu coba lagi.",
) -> None:
    """Cek sekaligus catat satu request dalam sliding window rate limit."""
    now = time.monotonic()
    cutoff = now - window_seconds
    bucket_key = (scope, key)
    with _LOCK:
        dq = _BUCKETS[bucket_key]
        while dq and dq[0] < cutoff:
            dq.popleft()
        if len(dq) >= max_requests:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=detail,
            )
        dq.append(now)


def clear_rate_limit(scope: str, key: str) -> None:
    with _LOCK:
        _BUCKETS.pop((scope, key), None)


def reset_rate_limits() -> None:
    """Reset seluruh bucket rate limit (untuk kebutuhan unit test)."""
    with _LOCK:
        _BUCKETS.clear()
