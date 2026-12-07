"""
models/athlete.py — Athlete profile schemas.

Collection: athletes
"""

from __future__ import annotations

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field

from app.models.common import PyObjectId

StudyGroup = Literal["intervention", "control"]


class StudyGroupUpdate(BaseModel):
    """Input schema for updating an athlete's RCT study group."""

    study_group: Optional[StudyGroup] = Field(
        default=None,
        description="RCT group assignment: 'intervention' (adaptive app) or 'control' (static protocol)",
    )


class AthleteCreate(BaseModel):
    """Input schema for creating an athlete profile."""

    user_id: str
    age: int = Field(..., ge=10, le=100)
    gender: str = Field(..., pattern="^(male|female|other)$")
    sport: str = Field(..., min_length=1, max_length=100)
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: int = Field(default=1, ge=1, le=104)
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    fcm_device_token: Optional[str] = None


class AthleteUpdate(BaseModel):
    """Partial update schema for athlete profile fields."""

    age: Optional[int] = Field(default=None, ge=10, le=100)
    gender: Optional[str] = Field(default=None, pattern="^(male|female|other)$")
    sport: Optional[str] = Field(default=None, min_length=1, max_length=100)
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: Optional[int] = Field(default=None, ge=1, le=104)
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    fcm_device_token: Optional[str] = None


class AthleteDocument(BaseModel):
    """Internal representation of an athlete document."""

    id: PyObjectId = Field(alias="_id")
    user_id: str
    age: Optional[int] = None
    gender: Optional[str] = None
    sport: Optional[str] = None
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: int = 1
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    fcm_device_token: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}


class AthletePublic(BaseModel):
    """Public response — safe to return to client."""

    id: PyObjectId = Field(alias="_id")
    user_id: str
    age: Optional[int] = None
    gender: Optional[str] = None
    sport: Optional[str] = None
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: int
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}
