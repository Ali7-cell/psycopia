"""
services/athlete_service.py — Athlete CRUD + linked user & pain sync logic.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDB
from app.repositories.athlete_repo import AthleteRepository
from app.repositories.pain_repo import PainRepository
from app.repositories.user_repo import UserRepository

logger = logging.getLogger(__name__)


class AthleteService:
    def __init__(self, db: PostgresDB):
        self.db = db
        self.repo = AthleteRepository(db)
        self.user_repo = UserRepository(db)
        self.pain_repo = PainRepository(db)

    async def create_profile(self, data: dict) -> dict:
        existing = await self.repo.find_by_user_id(data["user_id"])
        if existing is not None:
            update_fields = {k: v for k, v in data.items() if k != "user_id" and v is not None}
            return await self.update_profile(str(existing["id"]), update_fields)
        created = await self.repo.create(data)
        if data.get("pain_severity") is not None:
            await self.pain_repo.create(
                {
                    "athlete_id": str(created["id"]),
                    "pain_level": int(data["pain_severity"]),
                    "location": data.get("pain_locations") or "Knee (Patellar)",
                    "notes": data.get("injury_notes") or "Profile pain severity",
                    "recorded_at": datetime.now(timezone.utc),
                }
            )
            created = await self.repo.find_by_id(str(created["id"])) or created
        return created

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
        existing = await self.repo.find_by_id(athlete_id)
        if existing is None:
            raise NotFoundError("Athlete profile not found")

        # 1. Sync linked user table fields if supplied (full_name, email, phone)
        user_updates = {}
        for u_field in ("full_name", "email", "phone"):
            if u_field in data and data[u_field] is not None:
                val = str(data[u_field]).strip()
                if val or u_field == "phone":
                    user_updates[u_field] = val
        if user_updates:
            await self.user_repo.update(str(existing["user_id"]), user_updates)

        # 2. Update athlete table columns
        updated = await self.repo.update(athlete_id, data)

        # 3. If pain_severity or pain_locations was changed via profile, append pain_logs
        new_pain = data.get("pain_severity")
        new_loc = data.get("pain_locations")
        prev_pain = existing.get("pain_severity")
        prev_loc = existing.get("pain_locations")
        if new_pain is not None and (new_pain != prev_pain or (new_loc and new_loc != prev_loc)):
            await self.pain_repo.create(
                {
                    "athlete_id": athlete_id,
                    "pain_level": int(new_pain),
                    "location": (new_loc or prev_loc or "Knee (Patellar)").strip(),
                    "notes": data.get("injury_notes") or "Updated from athlete profile",
                    "recorded_at": datetime.now(timezone.utc),
                }
            )
            updated = await self.repo.find_by_id(athlete_id) or updated

        return updated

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
