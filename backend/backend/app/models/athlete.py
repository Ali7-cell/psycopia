"""
models/athlete.py — Athlete profile schemas.

Table: athletes (joined with users & clinical progress summaries)
"""

from __future__ import annotations

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, EmailStr, Field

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
    pain_severity: Optional[int] = Field(default=None, ge=0, le=10)
    pain_locations: Optional[str] = None
    injury_notes: Optional[str] = None
    diet_plan: Optional[str] = None
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    fcm_device_token: Optional[str] = None


class AthleteUpdate(BaseModel):
    """Partial update schema for athlete + linked user profile fields."""

    full_name: Optional[str] = Field(default=None, min_length=1, max_length=200)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    age: Optional[int] = Field(default=None, ge=10, le=100)
    gender: Optional[str] = Field(default=None, pattern="^(male|female|other)$")
    sport: Optional[str] = Field(default=None, min_length=1, max_length=100)
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: Optional[int] = Field(default=None, ge=1, le=104)
    pain_severity: Optional[int] = Field(default=None, ge=0, le=10)
    pain_locations: Optional[str] = None
    injury_notes: Optional[str] = None
    diet_plan: Optional[str] = None
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    fcm_device_token: Optional[str] = None


class AthleteDocument(BaseModel):
    """Internal representation of an athlete record."""

    id: PyObjectId = Field(alias="_id")
    user_id: str
    age: Optional[int] = None
    gender: Optional[str] = None
    sport: Optional[str] = None
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: int = 1
    pain_severity: Optional[int] = None
    pain_locations: Optional[str] = None
    injury_notes: Optional[str] = None
    diet_plan: Optional[str] = None
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    fcm_device_token: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}


class AthletePublic(BaseModel):
    """Public response — enriched with user details & live clinical metrics."""

    id: PyObjectId = Field(alias="_id")
    user_id: str
    full_name: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    age: Optional[int] = None
    gender: Optional[str] = None
    sport: Optional[str] = None
    injury_date: Optional[datetime] = None
    surgery_date: Optional[datetime] = None
    recovery_week: int
    pain_severity: Optional[int] = None
    pain_locations: Optional[str] = None
    injury_notes: Optional[str] = None
    diet_plan: Optional[str] = None
    adherence_percent: Optional[int] = None
    progress_percent: Optional[int] = None
    remaining_percent: Optional[int] = None
    assigned_therapist_id: Optional[str] = None
    study_group: Optional[StudyGroup] = None
    created_at: datetime
    updated_at: datetime

    model_config = {"populate_by_name": True}
