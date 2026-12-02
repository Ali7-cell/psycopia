"""
repositories/athlete_repo.py — PostgreSQL data access for the `athletes` table.
"""

from __future__ import annotations

import logging
from typing import Optional

from psycopg.errors import UniqueViolation

from app.core.exceptions import DatabaseError, DuplicateError, NotFoundError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)

_UPDATABLE_COLS = {
    "age",
    "gender",
    "sport",
    "injury_date",
    "surgery_date",
    "recovery_week",
    "assigned_therapist_id",
    "study_group",
    "fcm_device_token",
}


class AthleteRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def find_by_id(self, athlete_id: str) -> Optional[dict]:
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM athletes WHERE id = %s LIMIT 1",
                (aid,),
            )
        except Exception as exc:
            logger.exception("DB error in athlete find_by_id")
            raise DatabaseError() from exc

    async def find_by_user_id(self, user_id: str) -> Optional[dict]:
        uid = validate_uuid(user_id, "user ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM athletes WHERE user_id = %s LIMIT 1",
                (uid,),
            )
        except Exception as exc:
            logger.exception("DB error in athlete find_by_user_id")
            raise DatabaseError() from exc

    async def find_by_therapist(self, therapist_id: str) -> list[dict]:
        """Return all athletes assigned to a specific therapist, joined with user name/email."""
        tid = validate_uuid(therapist_id, "therapist ID")
        try:
            return await self.db.fetch_all(
                """
                SELECT a.*, u.full_name, u.email
                FROM athletes a
                JOIN users u ON u.id = a.user_id
                WHERE a.assigned_therapist_id = %s
                ORDER BY a.created_at DESC
                LIMIT 500
                """,
                (tid,),
            )
        except Exception as exc:
            logger.exception("DB error in find_by_therapist")
            raise DatabaseError() from exc

    async def find_all(self, limit: int = 500, skip: int = 0) -> list[dict]:
        """Return all athletes (for study aggregates and exports), joined with user name/email."""
        try:
            return await self.db.fetch_all(
                """
                SELECT a.*, u.full_name, u.email
                FROM athletes a
                JOIN users u ON u.id = a.user_id
                ORDER BY a.created_at DESC
                LIMIT %s OFFSET %s
                """,
                (limit, skip),
            )
        except Exception as exc:
            logger.exception("DB error in athlete find_all")
            raise DatabaseError() from exc

    async def create(self, athlete_data: dict) -> dict:
        uid = validate_uuid(athlete_data["user_id"], "user ID")
        tid = (
            validate_uuid(athlete_data["assigned_therapist_id"], "therapist ID")
            if athlete_data.get("assigned_therapist_id")
            else None
        )
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO athletes (
                    user_id, age, gender, sport, injury_date, surgery_date,
                    recovery_week, assigned_therapist_id, study_group, fcm_device_token
                )
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                RETURNING *
                """,
                (
                    uid,
                    athlete_data.get("age"),
                    athlete_data.get("gender"),
                    athlete_data.get("sport"),
                    athlete_data.get("injury_date") or None,
                    athlete_data.get("surgery_date") or None,
                    athlete_data.get("recovery_week", 1),
                    tid,
                    athlete_data.get("study_group"),
                    athlete_data.get("fcm_device_token"),
                ),
            )
            return row  # type: ignore[return-value]
        except UniqueViolation as exc:
            raise DuplicateError("Athlete profile already exists for this user") from exc
        except Exception as exc:
            logger.exception("DB error in athlete create")
            raise DatabaseError() from exc

    async def update(self, athlete_id: str, update_data: dict) -> dict:
        aid = validate_uuid(athlete_id, "athlete ID")
        fields = {k: v for k, v in update_data.items() if k in _UPDATABLE_COLS}
        if "assigned_therapist_id" in fields and fields["assigned_therapist_id"] is not None:
            fields["assigned_therapist_id"] = validate_uuid(
                fields["assigned_therapist_id"], "therapist ID"
            )
        if not fields:
            existing = await self.find_by_id(athlete_id)
            if existing is None:
                raise NotFoundError("Athlete not found")
            return existing

        set_clauses = [f"{col} = %s" for col in fields]
        set_clauses.append("updated_at = now()")
        params = list(fields.values()) + [aid]

        try:
            row = await self.db.fetch_one(
                f"UPDATE athletes SET {', '.join(set_clauses)} WHERE id = %s RETURNING *",
                params,
            )
            if row is None:
                raise NotFoundError("Athlete not found")
            return row
        except NotFoundError:
            raise
        except Exception as exc:
            logger.exception("DB error in athlete update")
            raise DatabaseError() from exc

    async def update_fcm_token(self, athlete_id: str, device_token: str) -> None:
        """Register/update FCM device token for push notifications."""
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            count = await self.db.execute(
                """
                UPDATE athletes
                SET fcm_device_token = %s, updated_at = now()
                WHERE id = %s
                """,
                (device_token, aid),
            )
            if count == 0:
                raise NotFoundError("Athlete not found")
        except NotFoundError:
            raise
        except Exception as exc:
            logger.exception("DB error in update_fcm_token")
            raise DatabaseError() from exc

    async def get_athletes_with_fcm_tokens(self) -> list[dict]:
        """Return all athletes that have a non-empty FCM device token."""
        try:
            return await self.db.fetch_all(
                """
                SELECT id, user_id, fcm_device_token
                FROM athletes
                WHERE fcm_device_token IS NOT NULL AND fcm_device_token <> ''
                LIMIT 500
                """
            )
        except Exception as exc:
            logger.exception("DB error in get_athletes_with_fcm_tokens")
            raise DatabaseError() from exc
