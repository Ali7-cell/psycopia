"""
models/pain.py — Pain log schemas.

Collection: pain_logs
NPRS (Numeric Pain Rating Scale): integer 0-10, strictly enforced.
"""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models.common import PyObjectId


class PainLogCreate(BaseModel):
    """Input schema for recording a pain entry."""

    athlete_id: str
    pain_level: int = Field(
        ...,
        ge=0,
        le=10,
        description="NPRS score 0 (no pain) to 10 (worst pain)",
    )
    location: str = Field(..., min_length=1, max_length=100)
    notes: Optional[str] = None
    recorded_at: Optional[datetime] = None


class PainLogDocument(BaseModel):
    """Internal representation in pain_logs collection."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    pain_level: int
    location: str
    notes: Optional[str] = None
    recorded_at: datetime
    created_at: datetime

    model_config = {"populate_by_name": True}


class PainLogPublic(BaseModel):
    """Public response schema."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    pain_level: int
    location: str
    notes: Optional[str] = None
    recorded_at: datetime
    created_at: datetime

    model_config = {"populate_by_name": True}
