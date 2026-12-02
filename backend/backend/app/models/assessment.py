"""
models/assessment.py — Clinical assessment schemas.

Collection: assessments
Supported instruments: IKDC, Y-Balance, MMT
Therapist-only write access (enforced at router/service level).
"""

from __future__ import annotations

from datetime import datetime
from enum import Enum
from typing import Optional

from pydantic import BaseModel, Field, field_validator

from app.models.common import PyObjectId


class AssessmentType(str, Enum):
    IKDC = "ikdc"  # International Knee Documentation Committee
    Y_BALANCE = "y_balance"  # Y-Balance test
    MMT = "mmt"  # Manual Muscle Testing
    LYSHOLM = "lysholm"  # Lysholm Knee Scoring Scale
    SINGLE_LEG_HOP = "single_leg_hop"  # Single-Leg Hop Test
    LEFS = "lefs"  # Lower Extremity Functional Scale


class AssessmentInstrumentType(BaseModel):
    """Metadata for an assessment instrument."""

    id: str
    type: AssessmentType
    name: str
    description: str
    duration_estimate: str
    score_range: str
    max_score: float
    items_count: Optional[int] = None
    status: str = "active"


class AssessmentCreate(BaseModel):
    """Input schema for recording an assessment (therapist only)."""

    athlete_id: str
    assessment_type: AssessmentType
    score: float
    max_score: Optional[float] = None
    item_scores: Optional[list[int]] = Field(
        default=None,
        description="Optional itemized scores (e.g., 20 items for LEFS)",
    )
    notes: Optional[str] = None

    @field_validator("score")
    @classmethod
    def score_range(cls, v: float) -> float:
        if v < 0:
            raise ValueError("Score cannot be negative")
        if v > 1000:
            raise ValueError("Score exceeds maximum allowed (1000)")
        return v

    @field_validator("item_scores")
    @classmethod
    def item_scores_valid(cls, v: Optional[list[int]]) -> Optional[list[int]]:
        if v is not None:
            for item in v:
                if item < 0:
                    raise ValueError(f"Item scores cannot be negative, got {item}")
        return v


class AssessmentDocument(BaseModel):
    """Internal representation in assessments collection."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    therapist_id: str  # Who recorded this assessment
    assessment_type: AssessmentType
    score: float
    max_score: Optional[float] = None
    item_scores: Optional[list[int]] = None
    notes: Optional[str] = None
    assessed_at: datetime
    created_at: datetime

    model_config = {"populate_by_name": True}


class AssessmentPublic(BaseModel):
    """Public response schema."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    therapist_id: str
    assessment_type: AssessmentType
    score: float
    max_score: Optional[float] = None
    item_scores: Optional[list[int]] = None
    notes: Optional[str] = None
    assessed_at: datetime
    created_at: datetime

    model_config = {"populate_by_name": True}
