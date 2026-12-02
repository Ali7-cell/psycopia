"""
models/invite.py — Therapist-to-Athlete invite schemas.
"""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, EmailStr, Field


class InviteCreate(BaseModel):
    """Payload when a therapist creates an invite."""
    email: EmailStr


class InvitePublic(BaseModel):
    """Public representation returned to the client."""
    id: str
    email: str
    therapist_id: str
    token: str
    status: str  # pending | accepted | expired
    created_at: datetime
    expires_at: datetime


class InviteValidation(BaseModel):
    """Returned when an athlete validates an invite token."""
    email: str
    therapist_id: str
    therapist_name: Optional[str] = None
    status: str
    expires_at: datetime
