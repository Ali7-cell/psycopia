"""
models/user.py — User and RefreshToken Pydantic schemas.

Collections: users, refresh_tokens
"""

from __future__ import annotations

import re
from datetime import datetime
from enum import Enum
from typing import Optional

from pydantic import BaseModel, EmailStr, Field, field_validator

from app.models.common import PyObjectId


# ── Roles ────────────────────────────────────────────────────────────

class UserRole(str, Enum):
    ATHLETE = "athlete"
    THERAPIST = "therapist"
    RESEARCHER = "researcher"


# ── User schemas ─────────────────────────────────────────────────────

class UserCreate(BaseModel):
    """Input schema for user registration."""

    email: EmailStr
    password: str = Field(..., min_length=8, max_length=128)
    full_name: str = Field(..., min_length=1, max_length=200)
    role: UserRole
    invite_token: Optional[str] = None
    phone: Optional[str] = None
    sport: Optional[str] = None
    age: Optional[int] = Field(default=None, ge=10, le=100)
    gender: Optional[str] = Field(default=None, pattern="^(male|female|other)$")
    pain_severity: Optional[int] = Field(default=None, ge=0, le=10)
    pain_locations: Optional[str] = None
    specialty: Optional[str] = None
    license_number: Optional[str] = None

    @field_validator("password")
    @classmethod
    def password_complexity(cls, v: str) -> str:
        """
        Enforce: >= 8 chars, at least one uppercase, one lowercase,
        one digit, one special character.
        """
        if not re.search(r"[A-Z]", v):
            raise ValueError("Password must contain at least one uppercase letter")
        if not re.search(r"[a-z]", v):
            raise ValueError("Password must contain at least one lowercase letter")
        if not re.search(r"\d", v):
            raise ValueError("Password must contain at least one digit")
        if not re.search(r"[^A-Za-z0-9]", v):
            raise ValueError(
                "Password must contain at least one special character"
            )
        return v


class UserUpdate(BaseModel):
    """Partial update schema for authenticated user profile."""

    full_name: Optional[str] = Field(default=None, min_length=1, max_length=200)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    specialty: Optional[str] = None
    license_number: Optional[str] = None


class UserDocument(BaseModel):
    """Internal representation of a user record."""

    id: PyObjectId = Field(alias="_id")
    email: str
    password_hash: str
    full_name: str
    role: UserRole
    phone: Optional[str] = None
    specialty: Optional[str] = None
    license_number: Optional[str] = None
    is_active: bool = True
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}


class UserPublic(BaseModel):
    """Public response schema — excludes password_hash."""

    id: PyObjectId = Field(alias="_id")
    email: str
    full_name: str
    role: UserRole
    phone: Optional[str] = None
    specialty: Optional[str] = None
    license_number: Optional[str] = None
    is_active: bool
    created_at: datetime

    model_config = {"populate_by_name": True}


class LoginRequest(BaseModel):
    """Login input."""

    email: EmailStr
    password: str


class TokenResponse(BaseModel):
    """Access + refresh token pair returned on login/refresh."""

    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class RefreshRequest(BaseModel):
    """Refresh token input."""

    refresh_token: str


# ── Refresh token document ───────────────────────────────────────────

class RefreshTokenDocument(BaseModel):
    """
    Stored in `refresh_tokens` table.

    Old tokens are soft-deleted (is_used=True) on rotation, NOT hard-deleted,
    so we can detect replay of already-rotated tokens as a theft signal.
    """

    id: PyObjectId = Field(alias="_id")
    token_hash: str  # SHA-256 hash, never the raw token
    user_id: str
    expires_at: datetime
    created_at: datetime

    # Soft-delete fields for reuse detection
    is_used: bool = False
    used_at: Optional[datetime] = None
    replaced_by_token_hash: Optional[str] = None

    model_config = {"populate_by_name": True}
