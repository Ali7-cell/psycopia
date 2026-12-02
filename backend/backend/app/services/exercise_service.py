"""
services/exercise_service.py — Exercise plan CRUD + auto-generation.

The auto-generation logic is a pure, testable function keyed off
the athlete's recovery_week.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from app.db.postgres import PostgresDB

from app.core.exceptions import NotFoundError
from app.repositories.exercise_repo import ExerciseRepository

logger = logging.getLogger(__name__)


# ── Pure function: exercise plan auto-generation ─────────────────────

def generate_exercise_plan(recovery_week: int) -> list[dict]:
    """
    Generate a phase-appropriate exercise plan based on recovery week.

    This is a pure function (no DB, no side effects) so it can be
    unit-tested independently.

    Recovery phases (typical ACL rehab timeline):
    - Weeks 1-2:   Phase 1 — Early post-op (gentle ROM, quad sets)
    - Weeks 3-6:   Phase 2 — Progressive ROM, light strengthening
    - Weeks 7-12:  Phase 3 — Strengthening, proprioception
    - Weeks 13-24: Phase 4 — Running, agility, sport-specific
    - Weeks 25+:   Return to Sport — full activity
    """
    if recovery_week <= 2:
        return [
            {"name": "Quad Sets", "sets": 3, "reps": 10, "duration_seconds": None,
             "notes": "Tighten thigh muscles, hold 5 seconds"},
            {"name": "Ankle Pumps", "sets": 3, "reps": 20, "duration_seconds": None,
             "notes": "Flex and point ankle rhythmically"},
            {"name": "Passive Knee Extension", "sets": 3, "reps": 1,
             "duration_seconds": 300, "notes": "Prop heel, let gravity extend knee"},
            {"name": "Heel Slides", "sets": 3, "reps": 15, "duration_seconds": None,
             "notes": "Slide heel toward buttocks gently"},
        ]
    elif recovery_week <= 6:
        return [
            {"name": "Straight Leg Raises", "sets": 3, "reps": 15,
             "duration_seconds": None, "notes": "All 4 directions"},
            {"name": "Mini Squats (0-45°)", "sets": 3, "reps": 15,
             "duration_seconds": None, "notes": "Use support, don't exceed 45° flexion"},
            {"name": "Stationary Bike", "sets": 1, "reps": 1,
             "duration_seconds": 900, "notes": "Low resistance, full ROM"},
            {"name": "Balance Board (double leg)", "sets": 3, "reps": 1,
             "duration_seconds": 60, "notes": "Focus on stability"},
        ]
    elif recovery_week <= 12:
        return [
            {"name": "Squats (0-90°)", "sets": 4, "reps": 12,
             "duration_seconds": None, "notes": "Controlled, full 90° range"},
            {"name": "Leg Press", "sets": 3, "reps": 12,
             "duration_seconds": None, "notes": "Moderate weight"},
            {"name": "Single Leg Balance", "sets": 3, "reps": 1,
             "duration_seconds": 45, "notes": "Eyes open, then closed"},
            {"name": "Hamstring Curls", "sets": 3, "reps": 15,
             "duration_seconds": None, "notes": "Light resistance"},
            {"name": "Step-ups", "sets": 3, "reps": 12,
             "duration_seconds": None, "notes": "15cm step height"},
        ]
    elif recovery_week <= 24:
        return [
            {"name": "Single Leg Squats", "sets": 4, "reps": 10,
             "duration_seconds": None, "notes": "Controlled descent"},
            {"name": "Lateral Lunges", "sets": 3, "reps": 12,
             "duration_seconds": None, "notes": "Each side"},
            {"name": "Light Jogging", "sets": 1, "reps": 1,
             "duration_seconds": 1200, "notes": "Flat surface, moderate pace"},
            {"name": "Agility Ladder", "sets": 3, "reps": 5,
             "duration_seconds": None, "notes": "Basic patterns"},
            {"name": "Plyometric Box Steps", "sets": 3, "reps": 8,
             "duration_seconds": None, "notes": "Low box, controlled landing"},
        ]
    else:
        return [
            {"name": "Sport-Specific Drills", "sets": 4, "reps": 10,
             "duration_seconds": None, "notes": "Progressive intensity"},
            {"name": "Single Leg Hop Tests", "sets": 3, "reps": 5,
             "duration_seconds": None, "notes": "For distance and control"},
            {"name": "Full Squats with Load", "sets": 4, "reps": 8,
             "duration_seconds": None, "notes": "Progressive weight"},
            {"name": "Cutting and Pivoting", "sets": 3, "reps": 8,
             "duration_seconds": None, "notes": "Controlled speed"},
            {"name": "Return-to-Sport Simulation", "sets": 1, "reps": 1,
             "duration_seconds": 1800, "notes": "Full practice session"},
        ]


class ExerciseService:
    def __init__(self, db: PostgresDB):
        self.repo = ExerciseRepository(db)

    async def create_log(self, data: dict) -> dict:
        if "session_date" not in data or data["session_date"] is None:
            data["session_date"] = datetime.now(timezone.utc)
        data["completed"] = data.get("completed", False)
        return await self.repo.create(data)

    async def get_log(self, exercise_id: str) -> dict:
        log = await self.repo.find_by_id(exercise_id)
        if log is None:
            raise NotFoundError("Exercise log not found")
        return log

    async def get_logs_for_athlete(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        return await self.repo.find_by_athlete(athlete_id, limit=limit)

    async def mark_completed(self, exercise_id: str) -> dict:
        return await self.repo.update(exercise_id, {"completed": True})

    async def auto_generate_plan(
        self,
        athlete_id: str,
        recovery_week: int,
        study_group: Optional[str] = None,
    ) -> dict:
        """
        Generate and save an exercise plan for the current recovery week.
        If study_group is 'control', serves standard static protocol.
        If study_group is 'intervention' or None, serves adaptive protocol.
        """
        exercises = generate_exercise_plan(recovery_week)
        is_adaptive = (study_group != "control")
        data = {
            "athlete_id": athlete_id,
            "exercises": exercises,
            "session_date": datetime.now(timezone.utc),
            "auto_generated": True,
            "is_adaptive": is_adaptive,
            "study_group": study_group,
            "completed": False,
        }
        return await self.repo.create(data)
