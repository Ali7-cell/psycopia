"""
repositories/assessment_repo.py — PostgreSQL data access for `assessments`.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from psycopg.types.json import Jsonb

from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)


class AssessmentRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def create(self, data: dict) -> dict:
        aid = validate_uuid(data["athlete_id"], "athlete ID")
        tid = validate_uuid(data["therapist_id"], "therapist ID")
        item_scores = (
            Jsonb(data["item_scores"]) if data.get("item_scores") is not None else None
        )
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO assessments (
                    athlete_id, therapist_id, assessment_type, score,
                    max_score, item_scores, notes, assessed_at
                )
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                RETURNING *
                """,
                (
                    aid,
                    tid,
                    data["assessment_type"],
                    data["score"],
                    data.get("max_score"),
                    item_scores,
                    data.get("notes"),
                    data.get("assessed_at", datetime.now(timezone.utc)),
                ),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in assessment create")
            raise DatabaseError() from exc

    async def find_by_id(self, assessment_id: str) -> Optional[dict]:
        asid = validate_uuid(assessment_id, "assessment ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM assessments WHERE id = %s LIMIT 1",
                (asid,),
            )
        except Exception as exc:
            logger.exception("DB error in assessment find_by_id")
            raise DatabaseError() from exc

    async def find_by_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            return await self.db.fetch_all(
                """
                SELECT * FROM assessments
                WHERE athlete_id = %s
                ORDER BY assessed_at DESC
                LIMIT %s
                """,
                (aid, limit),
            )
        except Exception as exc:
            logger.exception("DB error in assessment find_by_athlete")
            raise DatabaseError() from exc
