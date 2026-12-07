"""
models/exercise.py — Exercise plan and log schemas.

Table: exercise_logs
"""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models.common import PyObjectId


class ExerciseItem(BaseModel):
    """A single exercise in a plan, supporting per-item completion tracking."""

    name: str = Field(..., min_length=1, max_length=200)
    sets: int = Field(default=3, ge=1, le=20)
    reps: int = Field(default=10, ge=1, le=100)
    duration_seconds: Optional[int] = Field(default=None, ge=0, le=3600)
    purpose: Optional[str] = None
    instructions: Optional[str] = None
    notes: Optional[str] = None
    completed: bool = False


class ExerciseItemToggle(BaseModel):
    """Input schema for toggling an individual exercise item's completion."""

    completed: bool


class ExerciseCreate(BaseModel):
    """Input schema for logging or prescribing an exercise session."""

    athlete_id: str
    exercises: list[ExerciseItem] = Field(..., min_length=1)
    session_date: Optional[datetime] = None
    notes: Optional[str] = None
    plan_title: Optional[str] = None
    diet_notes: Optional[str] = None
    prescribed_by_therapist: bool = False
    auto_generated: bool = False


class ExerciseLogDocument(BaseModel):
    """Internal representation in exercise_logs table."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    exercises: list[dict]
    session_date: datetime
    completed: bool = False
    notes: Optional[str] = None
    plan_title: Optional[str] = None
    diet_notes: Optional[str] = None
    prescribed_by_therapist: bool = False
    therapist_id: Optional[str] = None
    acknowledged_by_athlete: bool = False
    auto_generated: bool = False
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}


class ExercisePublic(BaseModel):
    """Public response schema."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    exercises: list[dict]
    session_date: datetime
    completed: bool
    notes: Optional[str] = None
    plan_title: Optional[str] = None
    diet_notes: Optional[str] = None
    prescribed_by_therapist: bool = False
    therapist_id: Optional[str] = None
    acknowledged_by_athlete: bool = False
    auto_generated: bool
    created_at: datetime
    updated_at: Optional[datetime] = None

    model_config = {"populate_by_name": True}
