from contextlib import asynccontextmanager
import logging

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.core.config import settings
from app.services.blockchain_service import is_blockchain_configured

logger = logging.getLogger(__name__)


@asynccontextmanager
async def _lifespan(_app: FastAPI):
    if not is_blockchain_configured():
        logger.warning(
            "Konfigurasi blockchain (RPC/Private Key/Contract Address) belum lengkap. "
            "Audit on-chain tidak aktif sampai dikonfigurasi."
        )
    yield


app = FastAPI(
    title=settings.APP_NAME,
    description="Backend API untuk Geuchik Election System",
    version="1.0.0",
    lifespan=_lifespan,
)

# Konfigurasi CORS (Cross-Origin Resource Sharing)
# Origin diambil dari env CORS_ORIGINS (dipisahkan koma). Jangan gunakan "*"
# bersamaan dengan allow_credentials=True karena ditolak browser.
_cors_origins = [origin.strip() for origin in settings.CORS_ORIGINS.split(",") if origin.strip()]
_allow_all = "*" in _cors_origins

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"] if _allow_all else _cors_origins,
    allow_origin_regex=None if _allow_all else (settings.CORS_ORIGIN_REGEX or None),
    allow_credentials=not _allow_all,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["X-Total-Count"],
)

@app.get("/")
def read_root():
    return {"message": "Selamat datang di API Geuchik Election System"}

from app.api.api_router import api_router

app.include_router(api_router, prefix="/api")

