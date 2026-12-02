"""
services/auth_service.py — Authentication business logic.

Handles registration, login (with brute-force protection), refresh token
rotation with reuse detection, and logout.
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone

from app.core.config import settings
from app.core.exceptions import AuthError, DuplicateError
from app.db.postgres import PostgresDB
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
    ) -> dict:
        """
        Register a new user.

        Email uniqueness is enforced case-insensitively via the DB
        index, but we also do a pre-check here for a cleaner error.

        If invite_token is provided, the new athlete is auto-linked to
        the inviting therapist.
        """
        existing = await self.user_repo.find_by_email(email)
        if existing is not None:
            raise DuplicateError("A user with this email already exists")

        user_doc = {
            "email": email.lower().strip(),
            "password_hash": hash_password(password),
            "full_name": full_name,
            "role": role.value,
        }
        created = await self.user_repo.create(user_doc)

        # For athletes, always ensure an athlete profile row exists (linked to therapist if invited)
        if role == UserRole.ATHLETE:
            from app.repositories.athlete_repo import AthleteRepository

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
            await athlete_repo.create({
                "user_id": str(created["_id"]),
                "recovery_week": 1,
                "assigned_therapist_id": assigned_therapist_id,
            })

        return created

    # ── Login ────────────────────────────────────────────────

    async def login(self, email: str, password: str) -> TokenResponse:
        """
        Authenticate and return access + refresh token pair.

        Brute-force protection: check attempt counter BEFORE trying
        password verification.  Same error message for wrong password,
        unknown email, or lockout — never leaks email existence.
        """
        email_lower = email.lower().strip()

        # Check if locked out (raises 429 if so)
        check_brute_force(email_lower)

        # Generic message — same for unknown email AND wrong password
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

        # Success — reset brute-force counter
        reset_login_attempts(email_lower)

        user_id = str(user["_id"])
        token_data = {
            "sub": user_id,
            "email": user["email"],
            "role": user["role"],
        }

        access_token = create_access_token(token_data)
        refresh_token = create_refresh_token(token_data)

        # Store hashed refresh token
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
        """
        Rotate refresh token.  Three distinct outcomes:

        1. Hash not found in DB → garbage/invalid token → 401, no revocation.
        2. Hash found, is_used=False → legitimate rotation → issue new pair,
           soft-delete old token (mark_used).
        3. Hash found, is_used=True → replay of already-rotated token = THEFT
           → revoke ALL tokens for this user, 401 "re-login required".
        """
        # Decode the JWT first to get the user_id (needed for case 3)
        payload = decode_token(raw_refresh_token)
        if payload.get("type") != "refresh":
            raise AuthError("Invalid token type")

        user_id = payload.get("sub")
        if not user_id:
            raise AuthError("Invalid token payload")

        old_hash = hash_refresh_token(raw_refresh_token)
        token_record = await self.token_repo.find_by_hash(old_hash)

        # ── Case 1: hash not found → garbage token ──────────
        if token_record is None:
            raise AuthError("Invalid refresh token")

        # ── Case 3: hash found but already used → THEFT ─────
        if token_record.get("is_used", False):
            logger.warning(
                "SECURITY: Refresh token reuse detected for user %s. "
                "Revoking all tokens. Possible token theft.",
                user_id,
            )
            revoked = await self.token_repo.delete_all_for_user(user_id)
            logger.warning("Revoked %d refresh tokens for user %s", revoked, user_id)
            raise AuthError("Session compromised — please re-login")

        # ── Case 2: hash found, not used → legitimate rotation
        # Verify user still exists
        user = await self.user_repo.find_by_id(user_id)
        if user is None or not user.get("is_active", True):
            raise AuthError("User account not found or inactive")

        # Issue new pair
        token_data = {
            "sub": user_id,
            "email": user["email"],
            "role": user["role"],
        }
        new_access = create_access_token(token_data)
        new_refresh = create_refresh_token(token_data)
        new_hash = hash_refresh_token(new_refresh)

        # Soft-delete old token (mark as used, link to replacement)
        await self.token_repo.mark_used(old_hash, new_hash)

        # Store new token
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
        """
        Hard-delete the refresh token from DB.

        Logout is a legitimate end-of-session — no need to keep the
        record for reuse detection.
        """
        token_hash = hash_refresh_token(raw_refresh_token)
        await self.token_repo.delete_by_hash(token_hash)

    # ── User lookup ──────────────────────────────────────────

    async def get_user_by_id(self, user_id: str) -> dict:
        """Fetch a user by ID. Raises NotFoundError if missing."""
        user = await self.user_repo.find_by_id(user_id)
        if user is None:
            raise NotFoundError("User not found")
        return user
