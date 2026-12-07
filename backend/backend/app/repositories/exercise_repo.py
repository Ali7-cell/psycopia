"""
repositories/exercise_repo.py — PostgreSQL data access for `exercise_logs`.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from psycopg.types.json import Jsonb

from app.core.exceptions import DatabaseError, NotFoundError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)

_UPDATABLE_COLS = {
    "exercises",
    "session_date",
    "completed",
    "notes",
    "plan_title",
    "diet_notes",
    "prescribed_by_therapist",
    "therapist_id",
    "acknowledged_by_athlete",
    "auto_generated",
    "is_adaptive",
    "study_group",
}


class ExerciseRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def create(self, data: dict) -> dict:
        aid = validate_uuid(data["athlete_id"], "athlete ID")
        tid = (
            validate_uuid(data["therapist_id"], "therapist ID")
            if data.get("therapist_id")
            else None
        )
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO exercise_logs (
                    athlete_id, exercises, session_date, completed, notes,
                    plan_title, diet_notes, prescribed_by_therapist, therapist_id,
                    acknowledged_by_athlete, auto_generated, is_adaptive, study_group
                )
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                RETURNING *
                """,
                (
                    aid,
                    Jsonb(data.get("exercises", [])),
                    data.get("session_date", datetime.now(timezone.utc)),
                    data.get("completed", False),
                    data.get("notes"),
                    data.get("plan_title"),
                    data.get("diet_notes"),
                    data.get("prescribed_by_therapist", False),
                    tid,
                    data.get("acknowledged_by_athlete", False),
                    data.get("auto_generated", False),
                    data.get("is_adaptive", False),
                    data.get("study_group"),
                ),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in exercise create")
            raise DatabaseError() from exc

    async def find_by_id(self, exercise_id: str) -> Optional[dict]:
        eid = validate_uuid(exercise_id, "exercise ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM exercise_logs WHERE id = %s LIMIT 1",
                (eid,),
            )
        except Exception as exc:
            logger.exception("DB error in exercise find_by_id")
            raise DatabaseError() from exc

    async def find_by_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            return await self.db.fetch_all(
                """
                SELECT * FROM exercise_logs
                WHERE athlete_id = %s
                ORDER BY prescribed_by_therapist DESC, session_date DESC
                LIMIT %s
                """,
                (aid, limit),
            )
        except Exception as exc:
            logger.exception("DB error in exercise find_by_athlete")
            raise DatabaseError() from exc

    async def update(self, exercise_id: str, update_data: dict) -> dict:
        eid = validate_uuid(exercise_id, "exercise ID")
        fields = {k: v for k, v in update_data.items() if k in _UPDATABLE_COLS}
        if "exercises" in fields:
            fields["exercises"] = Jsonb(fields["exercises"])
        if "therapist_id" in fields and fields["therapist_id"] is not None:
            fields["therapist_id"] = validate_uuid(fields["therapist_id"], "therapist ID")
        if not fields:
            existing = await self.find_by_id(exercise_id)
            if existing is None:
                raise NotFoundError("Exercise log not found")
            return existing

        set_clauses = [f"{col} = %s" for col in fields]
        set_clauses.append("updated_at = now()")
        params = list(fields.values()) + [eid]

        try:
            row = await self.db.fetch_one(
                f"UPDATE exercise_logs SET {', '.join(set_clauses)} WHERE id = %s RETURNING *",
                params,
            )
            if row is None:
                raise NotFoundError("Exercise log not found")
            return row
        except NotFoundError:
            raise
        except Exception as exc:
            logger.exception("DB error in exercise update")
            raise DatabaseError() from exc

    async def count_completed_since(
        self, athlete_id: str, since: datetime
    ) -> int:
        """Count completed sessions (or sessions with >=1 completed exercise) since date."""
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            row = await self.db.fetch_one(
                """
                SELECT COUNT(*) AS cnt
                FROM exercise_logs e
                WHERE e.athlete_id = %s
                  AND e.updated_at >= %s
                  AND (
                    e.completed = TRUE
                    OR EXISTS (
                        SELECT 1
                        FROM jsonb_array_elements(
                            CASE WHEN jsonb_typeof(e.exercises) = 'array' THEN e.exercises ELSE '[]'::jsonb END
                        ) elem
                        WHERE (elem->>'completed')::boolean = TRUE
                    )
                  )
                """,
                (aid, since),
            )
            return int(row["cnt"]) if row else 0
        except Exception as exc:
            logger.exception("DB error in exercise count_completed_since")
            raise DatabaseError() from exc
