"""
routers/health.py — Health check endpoint.

GET /api/v1/health — no auth required.
Checks actual Neon PostgreSQL connectivity, not just returns 200 blindly.
"""

from __future__ import annotations

import logging

from fastapi import APIRouter, status
from fastapi.responses import JSONResponse

from app.db.postgres import get_database

logger = logging.getLogger(__name__)

router = APIRouter(tags=["health"])


@router.get("/health")
@router.get("/api/v1/health")
async def health_check():
    """
    Health check for deployment and monitoring tools.

    Performs a real PostgreSQL SELECT 1 ping — returns 503 if DB is unreachable.
    """
    try:
        db = get_database()
        ok = await db.ping()
        if not ok:
            raise RuntimeError("Ping returned false")
        return {"status": "ok", "db": "connected"}
    except Exception as exc:
        logger.error("Health check failed: %s", exc)
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={"status": "error", "db": "disconnected"},
        )
