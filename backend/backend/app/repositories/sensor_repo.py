"""
repositories/sensor_repo.py — PostgreSQL data access for `sensor_data`.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)


class SensorRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def insert_many(self, documents: list[dict]) -> int:
        """Insert validated sensor packets. Returns count inserted."""
        if not documents:
            return 0
        rows = []
        now = datetime.now(timezone.utc)
        for doc in documents:
            aid = validate_uuid(doc["athlete_id"], "athlete ID")
            rows.append(
                (
                    aid,
                    doc["gs"],
                    doc["sc"],
                    doc["sl"],
                    doc["pa"],
                    doc["ts"],
                    doc.get("hr"),
                    doc.get("emg"),
                    doc.get("received_at", now),
                )
            )
        try:
            await self.db.executemany(
                """
                INSERT INTO sensor_data (athlete_id, gs, sc, sl, pa, ts, hr, emg, received_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                """,
                rows,
            )
            return len(rows)
        except Exception as exc:
            logger.exception("DB error in sensor insert_many")
            raise DatabaseError() from exc

    async def find_by_athlete(
        self,
        athlete_id: str,
        limit: int = 500,
        skip: int = 0,
        ts_from: Optional[int] = None,
        ts_to: Optional[int] = None,
    ) -> list[dict]:
        """Query sensor data for an athlete, optionally filtered by time range."""
        aid = validate_uuid(athlete_id, "athlete ID")
        clauses = ["athlete_id = %s"]
        params: list = [aid]
        if ts_from is not None:
            clauses.append("ts >= %s")
            params.append(ts_from)
        if ts_to is not None:
            clauses.append("ts <= %s")
            params.append(ts_to)
        params.extend([limit, skip])
        try:
            return await self.db.fetch_all(
                f"""
                SELECT * FROM sensor_data
                WHERE {' AND '.join(clauses)}
                ORDER BY ts DESC
                LIMIT %s OFFSET %s
                """,
                params,
            )
        except Exception as exc:
            logger.exception("DB error in sensor find_by_athlete")
            raise DatabaseError() from exc

    async def count_by_athlete(self, athlete_id: str) -> int:
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            row = await self.db.fetch_one(
                "SELECT COUNT(*) AS cnt FROM sensor_data WHERE athlete_id = %s",
                (aid,),
            )
            return int(row["cnt"]) if row else 0
        except Exception as exc:
            logger.exception("DB error in sensor count_by_athlete")
            raise DatabaseError() from exc
