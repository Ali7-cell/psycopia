"""
repositories/protocol_audit_repo.py — PostgreSQL data access for `protocol_audit_log`.

INSERT-ONLY — audit logs are immutable.
"""

from __future__ import annotations

import logging

from psycopg.types.json import Jsonb

from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)


class ProtocolAuditRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def insert_audit_entry(
        self,
        protocol_id: str,
        athlete_id: str,
        changed_by_user_id: str,
        previous_values: dict,
        new_values: dict,
    ) -> dict:
        """Record an immutable audit entry for a protocol change."""
        pid = validate_uuid(protocol_id, "protocol ID")
        aid = validate_uuid(athlete_id, "athlete ID")
        uid = validate_uuid(changed_by_user_id, "user ID")
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO protocol_audit_log (
                    protocol_id, athlete_id, changed_by_user_id,
                    previous_values, new_values
                )
                VALUES (%s, %s, %s, %s, %s)
                RETURNING *
                """,
                (pid, aid, uid, Jsonb(previous_values), Jsonb(new_values)),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in protocol audit insert")
            raise DatabaseError() from exc

    async def get_audit_history(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        """All audit entries for a given athlete, most recent first."""
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            return await self.db.fetch_all(
                """
                SELECT * FROM protocol_audit_log
                WHERE athlete_id = %s
                ORDER BY changed_at DESC
                LIMIT %s
                """,
                (aid, limit),
            )
        except Exception as exc:
            logger.exception("DB error in protocol audit get_history")
            raise DatabaseError() from exc

    async def get_audit_history_for_protocol(
        self, protocol_id: str, limit: int = 100
    ) -> list[dict]:
        """All audit entries for a specific protocol."""
        pid = validate_uuid(protocol_id, "protocol ID")
        try:
            return await self.db.fetch_all(
                """
                SELECT * FROM protocol_audit_log
                WHERE protocol_id = %s
                ORDER BY changed_at DESC
                LIMIT %s
                """,
                (pid, limit),
            )
        except Exception as exc:
            logger.exception("DB error in protocol audit get_for_protocol")
            raise DatabaseError() from exc
