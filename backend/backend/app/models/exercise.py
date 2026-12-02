"""
models/exercise.py — Exercise plan and log schemas.

Collection: exercise_logs
"""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models.common import PyObjectId


class ExerciseItem(BaseModel):
    """A single exercise in a plan."""

    name: str = Field(..., min_length=1, max_length=200)
    sets: int = Field(..., ge=1, le=20)
    reps: int = Field(..., ge=1, le=100)
    duration_seconds: Optional[int] = Field(default=None, ge=0, le=3600)
    notes: Optional[str] = None


class ExerciseCreate(BaseModel):
    """Input schema for logging an exercise session."""

    athlete_id: str
    exercises: list[ExerciseItem] = Field(..., min_length=1)
    session_date: Optional[datetime] = None
    notes: Optional[str] = None
    auto_generated: bool = False


class ExerciseLogDocument(BaseModel):
    """Internal representation in exercise_logs collection."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    exercises: list[dict]
    session_date: datetime
    completed: bool = False
    notes: Optional[str] = None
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
    auto_generated: bool
    created_at: datetime

    model_config = {"populate_by_name": True}
