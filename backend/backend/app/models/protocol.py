"""
models/protocol.py — Rehab protocol schemas.

Collection: protocols
Therapist-only write access.  No embedded audit trail — audit entries
are stored in a separate protocol_audit_log collection.
"""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models.common import PyObjectId


class ProtocolCreate(BaseModel):
    """Input schema for creating/updating a protocol (therapist only)."""

    athlete_id: str
    title: str = Field(..., min_length=1, max_length=300)
    description: Optional[str] = None
    phase: str = Field(
        ...,
        pattern="^(phase_1|phase_2|phase_3|phase_4|return_to_sport)$",
        description="Rehab phase",
    )
    exercises: list[dict] = Field(default_factory=list)
    frequency_per_week: int = Field(..., ge=1, le=14)
    duration_weeks: int = Field(..., ge=1, le=52)
    notes: Optional[str] = None


class ProtocolDocument(BaseModel):
    """Internal representation in protocols collection."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    therapist_id: str
    title: str
    description: Optional[str] = None
    phase: str
    exercises: list[dict]
    frequency_per_week: int
    duration_weeks: int
    notes: Optional[str] = None
    is_active: bool = True
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}


class ProtocolPublic(BaseModel):
    """Public response schema."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    therapist_id: str
    title: str
    description: Optional[str] = None
    phase: str
    exercises: list[dict]
    frequency_per_week: int
    duration_weeks: int
    notes: Optional[str] = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}
