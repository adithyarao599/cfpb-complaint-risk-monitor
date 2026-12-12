"""Shared settings: paths, database connection details, logging.

Secrets come from the .env file (git-ignored) or real environment variables,
never from code.
"""
from __future__ import annotations

import logging
import os
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = PROJECT_ROOT / "data" / "raw"
LOG_DIR = PROJECT_ROOT / "logs"


def read_env_file(path: Path = PROJECT_ROOT / ".env") -> dict[str, str]:
    """Parse simple KEY=VALUE lines. Lines starting with # are comments."""
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip()
    return values


def setting(key: str, default: str | None = None) -> str:
    """Real environment variables win over .env, so CI or a teammate can override."""
    value = os.environ.get(key) or read_env_file().get(key) or default
    if value is None:
        raise KeyError(f"Missing setting {key}: add it to .env (see .env.example)")
    return value


def db_conninfo() -> str:
    """Connection string for psycopg, built from settings."""
    return (
        f"host={setting('POSTGRES_HOST', 'localhost')} "
        f"port={setting('POSTGRES_PORT', '5433')} "
        f"dbname={setting('POSTGRES_DB')} "
        f"user={setting('POSTGRES_USER')} "
        f"password={setting('POSTGRES_PASSWORD')}"
    )


def setup_logging(name: str) -> None:
    """Log to the console and to logs/<name>.log with timestamps."""
    LOG_DIR.mkdir(exist_ok=True)
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
        handlers=[
            logging.StreamHandler(),
            logging.FileHandler(LOG_DIR / f"{name}.log", encoding="utf-8"),
        ],
    )
