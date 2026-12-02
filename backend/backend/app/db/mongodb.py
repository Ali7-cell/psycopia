"""
db/mongodb.py — Motor async MongoDB client lifecycle.

Connection pool is sized conservatively (~5) for Railway free tier.
Exposes get_database() as a FastAPI dependency.
"""

from __future__ import annotations

import logging
from typing import Optional

from motor.motor_asyncio import AsyncIOMotorClient, AsyncIOMotorDatabase

from app.core.config import settings

logger = logging.getLogger(__name__)

# Module-level client/db references managed by lifespan hooks.
_client: Optional[AsyncIOMotorClient] = None
_database: Optional[AsyncIOMotorDatabase] = None


async def connect_to_mongo() -> None:
    """Open the Motor connection pool.  Call during app startup."""
    global _client, _database
    logger.info("Connecting to MongoDB…")
    _client = AsyncIOMotorClient(
        settings.MONGODB_URI,
        # Conservative pool for Railway free tier / 25 concurrent athletes
        maxPoolSize=5,
        minPoolSize=1,
        serverSelectionTimeoutMS=5000,
    )
    _database = _client[settings.MONGODB_DB_NAME]

    # Verify connectivity immediately so we fail fast on bad URI
    try:
        await _client.admin.command("ping")
        logger.info(
            "Connected to MongoDB — database: %s", settings.MONGODB_DB_NAME
        )
    except Exception:
        logger.exception("Failed to ping MongoDB on startup")
        raise


async def close_mongo_connection() -> None:
    """Close the Motor connection pool.  Call during app shutdown."""
    global _client, _database
    if _client is not None:
        _client.close()
        logger.info("Closed MongoDB connection")
    _client = None
    _database = None


def get_database() -> AsyncIOMotorDatabase:
    """
    FastAPI dependency — returns the active database handle.

    Usage:
        async def my_route(db = Depends(get_database)):
            ...
    """
    if _database is None:
        raise RuntimeError(
            "Database not initialised. Did the app lifespan start correctly?"
        )
    return _database
