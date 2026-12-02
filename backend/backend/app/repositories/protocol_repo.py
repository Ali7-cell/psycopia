"""
repositories/protocol_repo.py — PostgreSQL data access for `protocols`.
"""

from __future__ import annotations

import logging
from typing import Optional

from psycopg.types.json import Jsonb

from app.core.exceptions import DatabaseError, NotFoundError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)

_UPDATABLE_COLS = {
    "title",
    "description",
    "phase",
    "exercises",
    "frequency_per_week",
    "duration_weeks",
    "notes",
    "is_active",
}


class ProtocolRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def create(self, data: dict) -> dict:
        aid = validate_uuid(data["athlete_id"], "athlete ID")
        tid = validate_uuid(data["therapist_id"], "therapist ID")
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO protocols (
                    athlete_id, therapist_id, title, description, phase,
                    exercises, frequency_per_week, duration_weeks, notes, is_active
                )
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, TRUE)
                RETURNING *
                """,
                (
                    aid,
                    tid,
                    data["title"],
                    data.get("description"),
                    data["phase"],
                    Jsonb(data.get("exercises", [])),
                    data["frequency_per_week"],
                    data["duration_weeks"],
                    data.get("notes"),
                ),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in protocol create")
            raise DatabaseError() from exc

    async def find_by_id(self, protocol_id: str) -> Optional[dict]:
        pid = validate_uuid(protocol_id, "protocol ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM protocols WHERE id = %s LIMIT 1",
                (pid,),
            )
        except Exception as exc:
            logger.exception("DB error in protocol find_by_id")
            raise DatabaseError() from exc

    async def find_by_athlete(
        self, athlete_id: str, active_only: bool = True
    ) -> list[dict]:
        aid = validate_uuid(athlete_id, "athlete ID")
        active_clause = "AND is_active = TRUE" if active_only else ""
        try:
            return await self.db.fetch_all(
                f"""
                SELECT * FROM protocols
                WHERE athlete_id = %s {active_clause}
                ORDER BY updated_at DESC
                LIMIT 50
                """,
                (aid,),
            )
        except Exception as exc:
            logger.exception("DB error in protocol find_by_athlete")
            raise DatabaseError() from exc

    async def update(self, protocol_id: str, update_data: dict) -> dict:
        pid = validate_uuid(protocol_id, "protocol ID")
        fields = {k: v for k, v in update_data.items() if k in _UPDATABLE_COLS}
        if "exercises" in fields:
            fields["exercises"] = Jsonb(fields["exercises"])
        if not fields:
            existing = await self.find_by_id(protocol_id)
            if existing is None:
                raise NotFoundError("Protocol not found")
            return existing

        set_clauses = [f"{col} = %s" for col in fields]
        set_clauses.append("updated_at = now()")
        params = list(fields.values()) + [pid]

        try:
            row = await self.db.fetch_one(
                f"UPDATE protocols SET {', '.join(set_clauses)} WHERE id = %s RETURNING *",
                params,
            )
            if row is None:
                raise NotFoundError("Protocol not found")
            return row
        except NotFoundError:
            raise
        except Exception as exc:
            logger.exception("DB error in protocol update")
            raise DatabaseError() from exc
