"""
services/pain_service.py — Pain log business logic.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone

from app.db.postgres import PostgresDB

from app.core.exceptions import NotFoundError
from app.repositories.pain_repo import PainRepository

logger = logging.getLogger(__name__)


class PainService:
    def __init__(self, db: PostgresDB):
        self.repo = PainRepository(db)

    async def create_log(self, data: dict) -> dict:
        if "recorded_at" not in data or data["recorded_at"] is None:
            data["recorded_at"] = datetime.now(timezone.utc)
        return await self.repo.create(data)

    async def get_log(self, pain_id: str) -> dict:
        log = await self.repo.find_by_id(pain_id)
        if log is None:
            raise NotFoundError("Pain log not found")
        return log

    async def get_logs_for_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        return await self.repo.find_by_athlete(athlete_id, limit=limit)
