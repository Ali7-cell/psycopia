"""
services/auth_service.py — Authentication business logic.

Handles registration (with atomic athlete profile & initial pain severity),
login (with brute-force protection), refresh token rotation with reuse detection,
profile update, and logout.
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Optional

from app.core.config import settings
from app.core.exceptions import AuthError, DuplicateError, NotFoundError
from app.core.security import (
    check_brute_force,
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    hash_refresh_token,
    record_failed_login,
    reset_login_attempts,
    verify_password,
)
from app.db.postgres import PostgresDB
from app.models.user import TokenResponse, UserRole
from app.repositories.invite_repo import InviteRepository
from app.repositories.refresh_token_repo import RefreshTokenRepository
from app.repositories.user_repo import UserRepository

logger = logging.getLogger(__name__)


class AuthService:
    def __init__(self, db: PostgresDB):
        self.db = db
        self.user_repo = UserRepository(db)
        self.token_repo = RefreshTokenRepository(db)
        self.invite_repo = InviteRepository(db)

    # ── Register ─────────────────────────────────────────────

    async def register(
        self,
        email: str,
        password: str,
        full_name: str,
        role: UserRole,
        invite_token: str | None = None,
        phone: str | None = None,
        sport: str | None = None,
        age: int | None = None,
        gender: str | None = None,
        pain_severity: int | None = None,
        pain_locations: str | None = None,
        specialty: str | None = None,
        license_number: str | None = None,
    ) -> dict:
        """
        Register a new user and atomically provision their role profile.
        """
        existing = await self.user_repo.find_by_email(email)
        if existing is not None:
            raise DuplicateError("A user with this email already exists")

        user_doc = {
            "email": email.lower().strip(),
            "password_hash": hash_password(password),
            "full_name": full_name.strip(),
            "role": role.value,
            "phone": phone.strip() if phone else None,
            "specialty": specialty.strip() if specialty else None,
            "license_number": license_number.strip() if license_number else None,
        }
        created = await self.user_repo.create(user_doc)

        if role == UserRole.ATHLETE:
            from app.repositories.athlete_repo import AthleteRepository
            from app.repositories.pain_repo import PainRepository

            assigned_therapist_id = None
            if invite_token:
                invite = await self.invite_repo.find_by_token(invite_token)
                if invite and invite.get("status") == "pending":
                    expires_at = invite.get("expires_at")
                    if expires_at is not None:
                        if expires_at.tzinfo is None:
                            expires_at = expires_at.replace(tzinfo=timezone.utc)
                        if expires_at < datetime.now(timezone.utc):
                            invite = None
                    if invite and invite.get("email", "").lower() == email.lower().strip():
                        assigned_therapist_id = invite["therapist_id"]
                        await self.invite_repo.mark_accepted(invite_token)
                        logger.info(
                            "Athlete %s auto-linked to therapist %s via invite",
                            str(created["_id"]),
                            assigned_therapist_id,
                        )

            athlete_repo = AthleteRepository(self.db)
            clean_locations = pain_locations.strip() if pain_locations else None
            ath_row = await athlete_repo.create(
                {
                    "user_id": str(created["_id"]),
                    "age": age,
                    "gender": gender,
                    "sport": sport.strip() if sport else None,
                    "recovery_week": 1,
                    "pain_severity": pain_severity,
                    "pain_locations": clean_locations,
                    "assigned_therapist_id": assigned_therapist_id,
                }
            )

            if pain_severity is not None and ath_row:
                ath_id = str(ath_row.get("id") or ath_row.get("_id"))
                await PainRepository(self.db).create(
                    {
                        "athlete_id": ath_id,
                        "pain_level": pain_severity,
                        "location": clean_locations or "Knee (Patellar)",
                        "notes": "Initial onboarding severity check-in",
                        "recorded_at": datetime.now(timezone.utc),
                    }
                )

        return created

    # ── Login ────────────────────────────────────────────────

    async def login(self, email: str, password: str) -> TokenResponse:
        email_lower = email.lower().strip()
        check_brute_force(email_lower)

        generic_error = "Invalid email or password"

        user = await self.user_repo.find_by_email(email_lower)
        if user is None:
            record_failed_login(email_lower)
            raise AuthError(generic_error)

        if not user.get("is_active", True):
            record_failed_login(email_lower)
            raise AuthError(generic_error)

        if not verify_password(password, user["password_hash"]):
            record_failed_login(email_lower)
            raise AuthError(generic_error)

        reset_login_attempts(email_lower)

        user_id = str(user["_id"])
        token_data = {
            "sub": user_id,
            "email": user["email"],
            "role": user["role"],
        }

        access_token = create_access_token(token_data)
        refresh_token = create_refresh_token(token_data)

        refresh_hash = hash_refresh_token(refresh_token)
        expires_at = datetime.now(timezone.utc) + timedelta(
            days=settings.REFRESH_TOKEN_EXPIRE_DAYS
        )
        await self.token_repo.insert(refresh_hash, user_id, expires_at)

        return TokenResponse(
            access_token=access_token,
            refresh_token=refresh_token,
        )

    # ── Refresh (with rotation + reuse detection) ────────────

    async def refresh(self, raw_refresh_token: str) -> TokenResponse:
        payload = decode_token(raw_refresh_token)
        if payload.get("type") != "refresh":
            raise AuthError("Invalid token type")

        user_id = payload.get("sub")
        if not user_id:
            raise AuthError("Invalid token payload")

        old_hash = hash_refresh_token(raw_refresh_token)
        token_record = await self.token_repo.find_by_hash(old_hash)

        if token_record is None:
            raise AuthError("Invalid refresh token")

        if token_record.get("is_used", False):
            logger.warning(
                "SECURITY: Refresh token reuse detected for user %s. "
                "Revoking all tokens. Possible token theft.",
                user_id,
            )
            revoked = await self.token_repo.delete_all_for_user(user_id)
            logger.warning("Revoked %d refresh tokens for user %s", revoked, user_id)
            raise AuthError("Session compromised — please re-login")

        user = await self.user_repo.find_by_id(user_id)
        if user is None or not user.get("is_active", True):
            raise AuthError("User account not found or inactive")

        token_data = {
            "sub": user_id,
            "email": user["email"],
            "role": user["role"],
        }
        new_access = create_access_token(token_data)
        new_refresh = create_refresh_token(token_data)
        new_hash = hash_refresh_token(new_refresh)

        await self.token_repo.mark_used(old_hash, new_hash)

        expires_at = datetime.now(timezone.utc) + timedelta(
            days=settings.REFRESH_TOKEN_EXPIRE_DAYS
        )
        await self.token_repo.insert(new_hash, user_id, expires_at)

        return TokenResponse(
            access_token=new_access,
            refresh_token=new_refresh,
        )

    # ── Logout ───────────────────────────────────────────────

    async def logout(self, raw_refresh_token: str) -> None:
        token_hash = hash_refresh_token(raw_refresh_token)
        await self.token_repo.delete_by_hash(token_hash)

    # ── User lookup & update ─────────────────────────────────

    async def get_user_by_id(self, user_id: str) -> dict:
        user = await self.user_repo.find_by_id(user_id)
        if user is None:
            raise NotFoundError("User not found")
        return user

    async def update_user_profile(self, user_id: str, update_data: dict) -> dict:
        clean: dict[str, Optional[str]] = {}
        for key in ("full_name", "email", "phone", "specialty", "license_number"):
            if key in update_data and update_data[key] is not None:
                val = str(update_data[key]).strip()
                if val or key in ("phone", "specialty", "license_number"):
                    clean[key] = val
        if not clean:
            return await self.get_user_by_id(user_id)
        return await self.user_repo.update(user_id, clean)
