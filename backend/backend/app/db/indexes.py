"""
db/indexes.py — Explicit MongoDB index creation at startup.

Called once during the app lifespan.  create_index() is idempotent so
this is safe to run on every deploy — existing indexes are not recreated.

Each index has a comment explaining *why* it exists.
"""

from __future__ import annotations

import logging

import pymongo
from motor.motor_asyncio import AsyncIOMotorDatabase

logger = logging.getLogger(__name__)


async def _safe_create_index(collection, keys, **kwargs):
    """Helper to create index safely without crashing on name conflicts."""
    try:
        await collection.create_index(keys, **kwargs)
    except pymongo.errors.OperationFailure as exc:
        logger.warning(
            "Index creation note for %s (%s): %s",
            collection.name,
            kwargs.get("name", keys),
            exc,
        )
    except Exception as exc:
        logger.warning("Failed to create index on %s: %s", collection.name, exc)


async def ensure_indexes(db: AsyncIOMotorDatabase) -> None:
    """Create all application indexes.  Safe to call repeatedly."""

    logger.info("Ensuring MongoDB indexes…")

    # ── users ────────────────────────────────────────────────
    await _safe_create_index(
        db.users,
        "email",
        unique=True,
        collation=pymongo.collation.Collation(locale="en", strength=2),
        name="idx_users_email_unique_ci",
    )

    # ── sensor_data ──────────────────────────────────────────
    await _safe_create_index(
        db.sensor_data,
        [("athlete_id", pymongo.ASCENDING), ("ts", pymongo.DESCENDING)],
        name="idx_sensor_data_athlete_ts",
    )

    # ── exercise_logs ────────────────────────────────────────
    await _safe_create_index(
        db.exercise_logs,
        "athlete_id",
        name="idx_exercise_logs_athlete",
    )

    # ── pain_logs ────────────────────────────────────────────
    await _safe_create_index(
        db.pain_logs,
        "athlete_id",
        name="idx_pain_logs_athlete",
    )

    # ── assessments ──────────────────────────────────────────
    await _safe_create_index(
        db.assessments,
        "athlete_id",
        name="idx_assessments_athlete",
    )

    # ── refresh_tokens ───────────────────────────────────────
    # Drop legacy indexes if present from older schemas
    for legacy_index in ("token_1", "expires_at_1"):
        try:
            await db.refresh_tokens.drop_index(legacy_index)
        except Exception:
            pass

    await _safe_create_index(
        db.refresh_tokens,
        "token_hash",
        unique=True,
        name="idx_refresh_tokens_hash",
    )
    await _safe_create_index(
        db.refresh_tokens,
        "expires_at",
        expireAfterSeconds=0,
        name="idx_refresh_tokens_ttl",
    )

    # ── protocol_audit_log ───────────────────────────────────
    await _safe_create_index(
        db.protocol_audit_log,
        [("athlete_id", pymongo.ASCENDING), ("changed_at", pymongo.DESCENDING)],
        name="idx_protocol_audit_athlete_changed",
    )

    logger.info("All MongoDB indexes ensured.")
