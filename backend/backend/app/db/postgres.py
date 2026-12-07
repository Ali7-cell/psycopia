"""
db/postgres.py — PostgreSQL connection pool for Neon Postgres via psycopg3.

Uses psycopg_pool.ConnectionPool dispatched via anyio.to_thread.run_sync so
it works non-blockingly under any event loop (including Windows ProactorEventLoop
used by `uvicorn app.main:app` as well as Linux/Docker).
Normalizes UUID/date values for JSON & Pydantic compatibility and mirrors `id` -> `_id`.
"""

from __future__ import annotations

import logging
import uuid
from datetime import date, datetime
from typing import Any, Optional, Sequence

import anyio
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from app.core.config import settings
from app.core.exceptions import InvalidObjectIdError

logger = logging.getLogger(__name__)

_pool: Optional[ConnectionPool] = None


def validate_uuid(value: str, label: str = "ID") -> uuid.UUID:
    """Validate and parse a UUID string, raising InvalidObjectIdError (400) on failure."""
    try:
        return uuid.UUID(str(value))
    except (ValueError, TypeError, AttributeError) as exc:
        raise InvalidObjectIdError(f"Invalid {label}: {value}") from exc


def _normalize_row(row: Optional[dict[str, Any]]) -> Optional[dict[str, Any]]:
    """Convert UUID/date objects for JSON & Pydantic compatibility and mirror id -> _id."""
    if row is None:
        return None
    out: dict[str, Any] = {}
    for k, v in row.items():
        if isinstance(v, uuid.UUID):
            out[k] = str(v)
        elif isinstance(v, date) and not isinstance(v, datetime):
            out[k] = v.isoformat()
        else:
            out[k] = v
    if "id" in out and "_id" not in out:
        out["_id"] = out["id"]
    return out


class PostgresDB:
    """Async query wrapper around psycopg_pool.ConnectionPool."""

    def __init__(self, pool: ConnectionPool) -> None:
        self.pool = pool

    def _fetch_one_sync(
        self, query: str, params: Optional[Sequence[Any] | dict[str, Any]]
    ) -> Optional[dict[str, Any]]:
        for attempt in range(2):
            try:
                with self.pool.connection() as conn:
                    with conn.cursor(row_factory=dict_row) as cur:
                        cur.execute(query, params)
                        return _normalize_row(cur.fetchone())
            except Exception:
                if attempt == 1:
                    raise

    def _fetch_all_sync(
        self, query: str, params: Optional[Sequence[Any] | dict[str, Any]]
    ) -> list[dict[str, Any]]:
        for attempt in range(2):
            try:
                with self.pool.connection() as conn:
                    with conn.cursor(row_factory=dict_row) as cur:
                        cur.execute(query, params)
                        return [_normalize_row(r) for r in cur.fetchall() if r is not None]
            except Exception:
                if attempt == 1:
                    raise
        return []

    def _execute_sync(
        self, query: str, params: Optional[Sequence[Any] | dict[str, Any]]
    ) -> int:
        for attempt in range(2):
            try:
                with self.pool.connection() as conn:
                    with conn.cursor() as cur:
                        cur.execute(query, params)
                        return cur.rowcount
            except Exception:
                if attempt == 1:
                    raise
        return 0

    def _executemany_sync(
        self, query: str, params_seq: Sequence[Sequence[Any] | dict[str, Any]]
    ) -> None:
        with self.pool.connection() as conn:
            with conn.cursor() as cur:
                cur.executemany(query, params_seq)

    async def fetch_one(
        self, query: str, params: Optional[Sequence[Any] | dict[str, Any]] = None
    ) -> Optional[dict[str, Any]]:
        return await anyio.to_thread.run_sync(self._fetch_one_sync, query, params)

    async def fetch_all(
        self, query: str, params: Optional[Sequence[Any] | dict[str, Any]] = None
    ) -> list[dict[str, Any]]:
        return await anyio.to_thread.run_sync(self._fetch_all_sync, query, params)

    async def execute(
        self, query: str, params: Optional[Sequence[Any] | dict[str, Any]] = None
    ) -> int:
        return await anyio.to_thread.run_sync(self._execute_sync, query, params)

    async def executemany(
        self, query: str, params_seq: Sequence[Sequence[Any] | dict[str, Any]]
    ) -> None:
        if not params_seq:
            return
        await anyio.to_thread.run_sync(self._executemany_sync, query, params_seq)

    async def ping(self) -> bool:
        row = await self.fetch_one("SELECT 1 AS ok")
        return bool(row and row.get("ok") == 1)


async def connect_to_postgres() -> None:
    """Open the psycopg3 ConnectionPool and verify Neon connectivity."""
    global _pool
    logger.info("Connecting to Neon Postgres…")
    conninfo = settings.DATABASE_URL.replace("&channel_binding=require", "").replace("?channel_binding=require&", "?").replace("?channel_binding=require", "")
    _pool = ConnectionPool(
        conninfo=conninfo,
        min_size=0,
        max_size=5,
        max_idle=60.0,
        max_lifetime=300.0,
        timeout=15.0,
        check=ConnectionPool.check_connection,
        open=True,
        kwargs={"row_factory": dict_row, "autocommit": True, "connect_timeout": 10},
    )
    try:
        db = PostgresDB(_pool)
        await db.ping()
        logger.info("Connected to Neon Postgres successfully.")
    except Exception:
        logger.exception("Initial Neon Postgres ping failed; pool remains open for lazy reconnect")


async def close_postgres_connection() -> None:
    """Close the psycopg3 connection pool."""
    global _pool
    if _pool is not None:
        _pool.close()
        logger.info("Closed Neon Postgres connection pool")
    _pool = None


def get_database() -> PostgresDB:
    """FastAPI dependency returning the active PostgresDB wrapper."""
    if _pool is None:
        raise RuntimeError(
            "Database not initialised. Did the app lifespan start correctly?"
        )
    return PostgresDB(_pool)
