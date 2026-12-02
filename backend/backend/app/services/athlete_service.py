"""
services/athlete_service.py — Athlete CRUD + assignment logic.
"""

from __future__ import annotations

import logging
from typing import Optional

from app.db.postgres import PostgresDB

from app.core.exceptions import NotFoundError
from app.repositories.athlete_repo import AthleteRepository

logger = logging.getLogger(__name__)


class AthleteService:
    def __init__(self, db: PostgresDB):
        self.repo = AthleteRepository(db)

    async def create_profile(self, data: dict) -> dict:
        existing = await self.repo.find_by_user_id(data["user_id"])
        if existing is not None:
            update_fields = {k: v for k, v in data.items() if k != "user_id" and v is not None}
            return await self.repo.update(str(existing["id"]), update_fields)
        return await self.repo.create(data)

    async def get_profile(self, athlete_id: str) -> dict:
        profile = await self.repo.find_by_id(athlete_id)
        if profile is None:
            raise NotFoundError("Athlete profile not found")
        return profile

    async def get_by_user_id(self, user_id: str) -> dict:
        profile = await self.repo.find_by_user_id(user_id)
        if profile is None:
            raise NotFoundError("Athlete profile not found for this user")
        return profile

    async def update_profile(self, athlete_id: str, data: dict) -> dict:
        return await self.repo.update(athlete_id, data)

    async def assign_therapist(
        self, athlete_id: str, therapist_id: str
    ) -> dict:
        return await self.repo.update(
            athlete_id, {"assigned_therapist_id": therapist_id}
        )

    async def update_study_group(
        self, athlete_id: str, study_group: Optional[str]
    ) -> dict:
        return await self.repo.update(
            athlete_id, {"study_group": study_group}
        )

    async def update_fcm_token(
        self, athlete_id: str, device_token: str
    ) -> None:
        await self.repo.update_fcm_token(athlete_id, device_token)
