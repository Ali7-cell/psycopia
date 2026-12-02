"""
core/config.py — Application configuration via pydantic-settings.

Loads from .env file and validates all required fields at startup.
If a required var is missing, the app fails fast with a clear error.
"""

from __future__ import annotations

import json
import logging
from typing import Optional

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

logger = logging.getLogger(__name__)


class Settings(BaseSettings):
    """Central configuration — every field maps to an env var."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    # ── Neon PostgreSQL ──────────────────────────────────────
    DATABASE_URL: str = ""
    TEST_DATABASE_URL: Optional[str] = None
    MONGODB_URI: Optional[str] = None
    MONGODB_DB_NAME: str = "acl_rehab"

    # ── JWT ──────────────────────────────────────────────────
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    # ── General ──────────────────────────────────────────────
    ENVIRONMENT: str = "development"
    CORS_ORIGINS: str = ""

    # ── Firebase (optional — push notifications) ─────────────
    # Full Firebase service account JSON as a single-line string.
    # If omitted the app still starts but FCM push is disabled.
    FIREBASE_SERVICE_ACCOUNT_JSON: Optional[str] = None

    # ── Parsed helpers (not env vars) ────────────────────────
    _firebase_creds_dict: Optional[dict] = None

    @field_validator("DATABASE_URL")
    @classmethod
    def database_url_must_not_be_empty(cls, v: str) -> str:
        cleaned = v.lstrip("\ufeff").strip() if v else ""
        if not cleaned:
            raise ValueError("DATABASE_URL (Neon Postgres URI) is required and must not be empty")
        return cleaned

    @field_validator("JWT_SECRET_KEY")
    @classmethod
    def jwt_secret_must_not_be_empty(cls, v: str) -> str:
        if not v or not v.strip():
            raise ValueError("JWT_SECRET_KEY is required and must not be empty")
        return v.strip()

    @property
    def cors_origins_list(self) -> list[str]:
        """Parse comma-separated CORS_ORIGINS into a list."""
        if not self.CORS_ORIGINS:
            return []
        return [o.strip() for o in self.CORS_ORIGINS.split(",") if o.strip()]

    @property
    def firebase_credentials(self) -> Optional[dict]:
        """Parse FIREBASE_SERVICE_ACCOUNT_JSON into a dict, or None."""
        if self._firebase_creds_dict is not None:
            return self._firebase_creds_dict
        if not self.FIREBASE_SERVICE_ACCOUNT_JSON:
            return None
        try:
            self._firebase_creds_dict = json.loads(
                self.FIREBASE_SERVICE_ACCOUNT_JSON
            )
            return self._firebase_creds_dict
        except json.JSONDecodeError:
            logger.warning(
                "FIREBASE_SERVICE_ACCOUNT_JSON is set but contains invalid JSON. "
                "Push notifications will be disabled."
            )
            return None


# Singleton — imported everywhere as `from app.core.config import settings`
settings = Settings()  # type: ignore[call-arg]
