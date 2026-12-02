"""
repositories/pain_repo.py — PostgreSQL data access for `pain_logs`.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)


class PainRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def create(self, data: dict) -> dict:
        aid = validate_uuid(data["athlete_id"], "athlete ID")
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO pain_logs (athlete_id, pain_level, location, notes, recorded_at)
                VALUES (%s, %s, %s, %s, %s)
                RETURNING *
                """,
                (
                    aid,
                    data["pain_level"],
                    data["location"],
                    data.get("notes"),
                    data.get("recorded_at", datetime.now(timezone.utc)),
                ),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in pain create")
            raise DatabaseError() from exc

    async def find_by_id(self, pain_id: str) -> Optional[dict]:
        pid = validate_uuid(pain_id, "pain log ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM pain_logs WHERE id = %s LIMIT 1",
                (pid,),
            )
        except Exception as exc:
            logger.exception("DB error in pain find_by_id")
            raise DatabaseError() from exc

    async def find_by_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            return await self.db.fetch_all(
                """
                SELECT * FROM pain_logs
                WHERE athlete_id = %s
                ORDER BY recorded_at DESC
                LIMIT %s
                """,
                (aid, limit),
            )
        except Exception as exc:
            logger.exception("DB error in pain find_by_athlete")
            raise DatabaseError() from exc
