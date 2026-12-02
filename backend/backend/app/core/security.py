"""
core/security.py — Authentication & authorization utilities.

• Passwords: bcrypt (passlib) — slow, salted, correct for low-entropy secrets.
• Refresh tokens: SHA-256 (hashlib) — deterministic, required for DB index
  lookups. Refresh tokens are already high-entropy random values so bcrypt's
  brute-force resistance is unnecessary and its random salt would make lookup
  impossible.
• JWT: python-jose for access/refresh token creation and verification.
• Login brute-force: in-memory per-email sliding-window tracker.
"""

from __future__ import annotations

import hashlib
import logging
import time
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from typing import Annotated, Optional

from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer
from jose import JWTError, jwt
from passlib.context import CryptContext

from app.core.config import settings

logger = logging.getLogger(__name__)

# ── Password hashing (bcrypt — for user passwords ONLY) ──────────────
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")


def hash_password(password: str) -> str:
    """Hash a user password with bcrypt."""
    return pwd_context.hash(password)


def verify_password(plain: str, hashed: str) -> bool:
    """Verify a plain password against its bcrypt hash."""
    return pwd_context.verify(plain, hashed)


# ── Refresh token hashing (SHA-256 — for refresh tokens ONLY) ────────
def hash_refresh_token(token: str) -> str:
    """
    Deterministic SHA-256 hash of a refresh token.

    SHA-256 (not bcrypt) because:
    - Refresh tokens are high-entropy random strings, not guessable passwords.
    - We need deterministic output to look up the hash in a DB index.
    - Bcrypt's random salt means the same input produces a different hash
      every time, making find_by_hash() impossible.
    """
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


# ── JWT creation ─────────────────────────────────────────────────────
def create_access_token(
    data: dict,
    expires_delta: Optional[timedelta] = None,
) -> str:
    """Create a short-lived access JWT."""
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + (
        expires_delta
        or timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )
    to_encode.update({"exp": expire, "type": "access"})
    return jwt.encode(
        to_encode,
        settings.JWT_SECRET_KEY,
        algorithm=settings.JWT_ALGORITHM,
    )


import uuid


def create_refresh_token(
    data: dict,
    expires_delta: Optional[timedelta] = None,
) -> str:
    """Create a long-lived refresh JWT with unique JTI."""
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + (
        expires_delta
        or timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    )
    to_encode.update({"exp": expire, "type": "refresh", "jti": str(uuid.uuid4())})
    return jwt.encode(
        to_encode,
        settings.JWT_SECRET_KEY,
        algorithm=settings.JWT_ALGORITHM,
    )


def decode_token(token: str) -> dict:
    """
    Decode and validate a JWT.  Raises HTTPException 401 on any failure
    (expired, malformed, bad signature, etc.).
    """
    try:
        payload = jwt.decode(
            token,
            settings.JWT_SECRET_KEY,
            algorithms=[settings.JWT_ALGORITHM],
        )
        return payload
    except JWTError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Could not validate credentials",
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc


# ── OAuth2 scheme ────────────────────────────────────────────────────
oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login")


async def get_current_user(
    token: Annotated[str, Depends(oauth2_scheme)],
) -> dict:
    """
    FastAPI dependency — decode JWT, return payload.

    The caller (router / service) should then look up the user in the DB
    and verify the account still exists and is active.  We return the
    raw payload here so the lookup can happen in the service layer.
    """
    payload = decode_token(token)
    user_id: Optional[str] = payload.get("sub")
    token_type: Optional[str] = payload.get("type")
    if user_id is None or token_type != "access":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Could not validate credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return payload


def require_role(*allowed_roles: str):
    """
    Factory that returns a FastAPI dependency enforcing role-based access.

    Usage:
        @router.get("/admin", dependencies=[Depends(require_role("therapist", "researcher"))])
    """

    async def role_checker(
        current_user: Annotated[dict, Depends(get_current_user)],
    ) -> dict:
        user_role = current_user.get("role")
        if user_role not in allowed_roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient permissions",
            )
        return current_user

    return role_checker


# ── Login brute-force protection ─────────────────────────────────────
# In-memory, single-instance only. See README "Scaling Limitation".

_MAX_ATTEMPTS = 5
_WINDOW_SECONDS = 15 * 60  # 15 minutes
_COOLDOWN_SECONDS = 15 * 60  # 15 minutes lockout

# {email: [(timestamp, ...), ...]}
_login_attempts: dict[str, list[float]] = defaultdict(list)
# {email: lockout_until_timestamp}
_lockouts: dict[str, float] = {}


def check_brute_force(email: str) -> None:
    """
    Call BEFORE attempting password verification.

    Raises 429 if the email is currently locked out.
    Uses the same generic message regardless of whether the email
    exists in the system, to prevent user enumeration.
    """
    email_lower = email.lower().strip()
    now = time.time()

    # Check active lockout
    if email_lower in _lockouts:
        if now < _lockouts[email_lower]:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many login attempts. Please try again later.",
            )
        else:
            # Lockout expired — clear it
            del _lockouts[email_lower]
            _login_attempts[email_lower].clear()


def record_failed_login(email: str) -> None:
    """Record a failed login attempt.  Lock out after _MAX_ATTEMPTS."""
    email_lower = email.lower().strip()
    now = time.time()

    # Prune old attempts outside the window
    _login_attempts[email_lower] = [
        ts
        for ts in _login_attempts[email_lower]
        if now - ts < _WINDOW_SECONDS
    ]
    _login_attempts[email_lower].append(now)

    if len(_login_attempts[email_lower]) >= _MAX_ATTEMPTS:
        _lockouts[email_lower] = now + _COOLDOWN_SECONDS
        logger.warning("Login lockout triggered for email: %s", email_lower)


def reset_login_attempts(email: str) -> None:
    """Call on successful login to reset the counter."""
    email_lower = email.lower().strip()
    _login_attempts.pop(email_lower, None)
    _lockouts.pop(email_lower, None)
