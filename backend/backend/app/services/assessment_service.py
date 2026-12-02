"""
services/assessment_service.py — Assessment business logic.

Therapist-only write access is enforced at the router level via
role guards; this service handles data + validation logic.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone

from app.db.postgres import PostgresDB

from app.core.exceptions import NotFoundError
from app.repositories.assessment_repo import AssessmentRepository

logger = logging.getLogger(__name__)


class AssessmentService:
    def __init__(self, db: PostgresDB):
        self.repo = AssessmentRepository(db)

    async def create_assessment(
        self, data: dict, therapist_id: str
    ) -> dict:
        data["therapist_id"] = therapist_id
        data["assessed_at"] = data.get("assessed_at") or datetime.now(timezone.utc)
        return await self.repo.create(data)

    async def get_assessment(self, assessment_id: str) -> dict:
        result = await self.repo.find_by_id(assessment_id)
        if result is None:
            raise NotFoundError("Assessment not found")
        return result

    async def get_for_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        return await self.repo.find_by_athlete(athlete_id, limit=limit)
