"""
services/pain_service.py — Pain log business logic + athlete profile snapshot sync.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone

from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDB
from app.repositories.athlete_repo import AthleteRepository
from app.repositories.pain_repo import PainRepository

logger = logging.getLogger(__name__)


class PainService:
    def __init__(self, db: PostgresDB):
        self.db = db
        self.repo = PainRepository(db)
        self.athlete_repo = AthleteRepository(db)

    async def create_log(self, data: dict) -> dict:
        if "recorded_at" not in data or data["recorded_at"] is None:
            data["recorded_at"] = datetime.now(timezone.utc)
        created = await self.repo.create(data)
        try:
            snap_update = {
                "pain_severity": int(data["pain_level"]),
                "pain_locations": str(data.get("location") or ""),
            }
            if data.get("notes"):
                snap_update["injury_notes"] = str(data["notes"])
            await self.athlete_repo.update(str(data["athlete_id"]), snap_update)
        except Exception:
            logger.debug("Non-fatal: could not mirror pain log onto athlete snapshot")
        return created

    async def get_log(self, pain_id: str) -> dict:
        log = await self.repo.find_by_id(pain_id)
        if log is None:
            raise NotFoundError("Pain log not found")
        return log

    async def get_logs_for_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        return await self.repo.find_by_athlete(athlete_id, limit=limit)
