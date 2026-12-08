"""Buat database geuchik_election jika belum ada.

Kredensial diambil dari environment (DB_HOST, DB_PORT, DB_USER, DB_PASSWORD,
DB_NAME) / DATABASE_URL, bukan hardcoded.
"""
import os
import re
import sys
from urllib.parse import unquote, urlparse

import pymysql


def _read_dotenv(path: str = ".env") -> dict:
    """Baca file .env sederhana tanpa dependensi tambahan."""
    values: dict = {}
    if not os.path.exists(path):
        return values
    try:
        with open(path, encoding="utf-8") as handle:
            for raw_line in handle:
                line = raw_line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, _, value = line.partition("=")
                values[key.strip()] = value.strip().strip('"').strip("'")
    except OSError:
        pass
    return values


def _connection_params(dotenv: dict) -> dict:
    def get(name: str, default: str = "") -> str:
        return os.getenv(name) or dotenv.get(name) or default

    database_url = get("DATABASE_URL")
    if database_url:
        # Format: mysql+pymysql://user:password@host:port/dbname
        parsed = urlparse(database_url)
        return {
            "host": parsed.hostname or "127.0.0.1",
            "port": parsed.port or 3306,
            "user": unquote(parsed.username) if parsed.username else "root",
            "password": unquote(parsed.password) if parsed.password else "",
            "database": unquote((parsed.path or "").lstrip("/")) or "geuchik_election",
        }

    return {
        "host": get("DB_HOST", "127.0.0.1"),
        "port": int(get("DB_PORT", "3306")),
        "user": get("DB_USER", "root"),
        "password": get("DB_PASSWORD", ""),
        "database": get("DB_NAME", "geuchik_election"),
    }


def main() -> int:
    params = _connection_params(_read_dotenv())
    database = params.pop("database")

    # Nama database tidak bisa diparameterisasi; validasi agar aman.
    if not re.fullmatch(r"[A-Za-z0-9_]+", database):
        print(f"Nama database tidak valid: {database}")
        return 1

    try:
        connection = pymysql.connect(**params)
        cursor = connection.cursor()
        cursor.execute(
            f"CREATE DATABASE IF NOT EXISTS `{database}` "
            "CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
        )
        connection.commit()
        connection.close()
        print(f"Database '{database}' checked/created successfully.")
        return 0
    except Exception as exc:  # noqa: BLE001
        print(f"Error checking/creating database: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
