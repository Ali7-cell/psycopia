"""
main.py — FastAPI application entry point.

Lifespan:
  Startup → connect DB → create indexes → init Firebase → start scheduler
  Shutdown → close DB → stop scheduler

Single-instance warning logged at startup (see README "Scaling Limitation").
"""

from __future__ import annotations

import logging
from contextlib import asynccontextmanager

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import settings
from app.core.exceptions import register_exception_handlers
from app.db.postgres import close_postgres_connection, connect_to_postgres, get_database
from app.middleware.logging import RequestLoggingMiddleware
from app.middleware.rate_limit import SensorRateLimitMiddleware
from app.services.notification_service import NotificationService, init_firebase

# ── Logging setup ────────────────────────────────────────────────────
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s — %(message)s",
)
logger = logging.getLogger(__name__)

# ── Scheduler ────────────────────────────────────────────────────────
scheduler = AsyncIOScheduler()


async def _daily_reminder_job():
    """Scheduled job: send daily exercise reminders to all athletes."""
    try:
        db = get_database()
        service = NotificationService(db)
        result = await service.send_daily_exercise_reminders()
        logger.info("Daily reminder job completed: %s", result)
    except Exception:
        logger.exception("Daily reminder job failed")


# ── Lifespan ─────────────────────────────────────────────────────────

@asynccontextmanager
async def lifespan(app: FastAPI):
    """Startup and shutdown hooks."""
    # ── Startup ──────────────────────────────────────────────
    await connect_to_postgres()

    # Firebase (optional — fails gracefully if no credentials)
    init_firebase()

    # Scheduler: daily exercise reminders at 08:00 UTC
    scheduler.add_job(
        _daily_reminder_job,
        "cron",
        hour=8,
        minute=0,
        id="daily_exercise_reminder",
        replace_existing=True,
    )
    scheduler.start()
    logger.info("APScheduler started — daily exercise reminder at 08:00 UTC")

    # ⚠️ Single-instance warning
    logger.warning(
        "Running with in-memory rate limiting, brute-force protection, "
        "and single-process scheduler. Do NOT scale to multiple instances "
        "without migrating to Redis-backed solutions."
    )

    logger.info("ACL Rehab Backend started — environment: %s", settings.ENVIRONMENT)

    yield

    # ── Shutdown ─────────────────────────────────────────────
    scheduler.shutdown(wait=False)
    await close_postgres_connection()
    logger.info("ACL Rehab Backend shut down cleanly.")


# ── App factory ──────────────────────────────────────────────────────

app = FastAPI(
    title="ACL Rehab API",
    description="Sensor-Based ACL Rehabilitation Backend",
    version="1.0.0",
    lifespan=lifespan,
)


@app.get("/")
async def root():
    return {
        "message": "ACL Rehab API is running",
        "docs": "/docs",
        "health": "/health",
        "version": "1.0.0",
    }

# ── CORS ─────────────────────────────────────────────────────────────
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list or ["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── Custom middleware ────────────────────────────────────────────────
app.add_middleware(RequestLoggingMiddleware)
app.add_middleware(SensorRateLimitMiddleware)

# ── Exception handlers ───────────────────────────────────────────────
register_exception_handlers(app)

# ── Routers ──────────────────────────────────────────────────────────
from app.routers import (
    assessments,
    athletes,
    auth,
    exercises,
    health,
    notifications,
    pain,
    protocols,
    reports,
    researcher,
    sensors,
    therapist,
    websocket,
)

app.include_router(auth.router)
app.include_router(health.router)
app.include_router(athletes.router)
app.include_router(sensors.router)
app.include_router(exercises.router)
app.include_router(pain.router)
app.include_router(assessments.router)
app.include_router(protocols.router)
app.include_router(therapist.router)
app.include_router(researcher.router)
app.include_router(reports.router)
app.include_router(websocket.router)
app.include_router(notifications.router)
