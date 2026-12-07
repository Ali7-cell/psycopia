"""
services/exercise_service.py — Exercise plan CRUD, per-item completion toggle,
therapist prescription acknowledgment, and phase-based auto-generation.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from app.core.exceptions import NotFoundError, ValidationError
from app.db.postgres import PostgresDB
from app.repositories.exercise_repo import ExerciseRepository

logger = logging.getLogger(__name__)


# ── Pure function: exercise plan auto-generation ─────────────────────

def generate_exercise_plan(recovery_week: int) -> list[dict]:
    """
    Generate a phase-appropriate exercise plan based on recovery week.
    Pure function (no DB, no side effects) so it can be unit-tested independently.
    """
    if recovery_week <= 2:
        items = [
            {
                "name": "Quad Sets",
                "sets": 3,
                "reps": 10,
                "duration_seconds": 480,
                "purpose": "VMO isometric activation & graft protection",
                "instructions": "Tighten thigh muscles pressing back of knee down, hold 5 seconds.",
                "notes": "Tighten thigh muscles, hold 5 seconds",
                "completed": False,
            },
            {
                "name": "Ankle Pumps",
                "sets": 3,
                "reps": 20,
                "duration_seconds": 360,
                "purpose": "Circulation & DVT prevention",
                "instructions": "Flex and point ankle rhythmically through full pain-free range.",
                "notes": "Flex and point ankle rhythmically",
                "completed": False,
            },
            {
                "name": "Passive Knee Extension",
                "sets": 3,
                "reps": 1,
                "duration_seconds": 300,
                "purpose": "Terminal 0° knee extension restoration",
                "instructions": "Prop heel on rolled towel and allow gravity to gently extend the knee.",
                "notes": "Prop heel, let gravity extend knee",
                "completed": False,
            },
            {
                "name": "Heel Slides",
                "sets": 3,
                "reps": 15,
                "duration_seconds": 600,
                "purpose": "Controlled early knee flexion ROM",
                "instructions": "Slide heel toward buttocks gently within pain-free flexion target.",
                "notes": "Slide heel toward buttocks gently",
                "completed": False,
            },
        ]
    elif recovery_week <= 6:
        items = [
            {
                "name": "Straight Leg Raises",
                "sets": 3,
                "reps": 15,
                "duration_seconds": 600,
                "purpose": "Hip flexor & quad control without extension lag",
                "instructions": "Lock quad fully before lifting leg 45° in all 4 planes.",
                "notes": "All 4 directions",
                "completed": False,
            },
            {
                "name": "Mini Squats (0-45°)",
                "sets": 3,
                "reps": 15,
                "duration_seconds": 600,
                "purpose": "Closed-chain quadriceps strengthening",
                "instructions": "Use support if needed; keep knee aligned over second toe up to 45° flexion.",
                "notes": "Use support, don't exceed 45° flexion",
                "completed": False,
            },
            {
                "name": "Stationary Bike",
                "sets": 1,
                "reps": 1,
                "duration_seconds": 900,
                "purpose": "Cyclic ROM & joint lubrication",
                "instructions": "Pedal smoothly with low resistance through full revolution.",
                "notes": "Low resistance, full ROM",
                "completed": False,
            },
            {
                "name": "Balance Board (double leg)",
                "sets": 3,
                "reps": 1,
                "duration_seconds": 60,
                "purpose": "Bilateral neuromuscular proprioception",
                "instructions": "Maintain level board posture with slight knee bend.",
                "notes": "Focus on stability",
                "completed": False,
            },
        ]
    elif recovery_week <= 12:
        items = [
            {
                "name": "Squats (0-90°)",
                "sets": 4,
                "reps": 12,
                "duration_seconds": 720,
                "purpose": "Progressive quadriceps & glute hypertrophy",
                "instructions": "Controlled 3-second eccentric descent to 90° knee flexion.",
                "notes": "Controlled, full 90° range",
                "completed": False,
            },
            {
                "name": "Leg Press",
                "sets": 3,
                "reps": 12,
                "duration_seconds": 600,
                "purpose": "Bilateral lower-limb force production",
                "instructions": "Press moderate weight smoothly without locking knees at top.",
                "notes": "Moderate weight",
                "completed": False,
            },
            {
                "name": "Single Leg Balance",
                "sets": 3,
                "reps": 1,
                "duration_seconds": 45,
                "purpose": "Unilateral dynamic knee stability",
                "instructions": "Hold single-leg stance with level pelvis; progress from eyes open to closed.",
                "notes": "Eyes open, then closed",
                "completed": False,
            },
            {
                "name": "Hamstring Curls",
                "sets": 3,
                "reps": 15,
                "duration_seconds": 600,
                "purpose": "Posterior chain co-contraction & ACL protection",
                "instructions": "Curl against light-moderate resistance with smooth eccentric control.",
                "notes": "Light resistance",
                "completed": False,
            },
            {
                "name": "Step-ups",
                "sets": 3,
                "reps": 12,
                "duration_seconds": 600,
                "purpose": "Functional unilateral concentric control",
                "instructions": "Drive through heel on 15cm step while preventing dynamic knee valgus.",
                "notes": "15cm step height",
                "completed": False,
            },
        ]
    elif recovery_week <= 24:
        items = [
            {
                "name": "Single Leg Squats",
                "sets": 4,
                "reps": 10,
                "duration_seconds": 720,
                "purpose": "Unilateral eccentric control & limb symmetry",
                "instructions": "Descend slowly on surgical limb keeping knee aligned with toes.",
                "notes": "Controlled descent",
                "completed": False,
            },
            {
                "name": "Lateral Lunges",
                "sets": 3,
                "reps": 12,
                "duration_seconds": 600,
                "purpose": "Frontal plane hip & knee stabilization",
                "instructions": "Step laterally and sit hips back on each side with upright torso.",
                "notes": "Each side",
                "completed": False,
            },
            {
                "name": "Light Jogging",
                "sets": 1,
                "reps": 1,
                "duration_seconds": 1200,
                "purpose": "Linear impact tolerance & gait symmetry",
                "instructions": "Jog on flat surface at moderate cadence with ACL sensor attached.",
                "notes": "Flat surface, moderate pace",
                "completed": False,
            },
            {
                "name": "Agility Ladder",
                "sets": 3,
                "reps": 5,
                "duration_seconds": 600,
                "purpose": "Footwork coordination & neuromuscular speed",
                "instructions": "Complete basic forward and lateral ladder patterns cleanly.",
                "notes": "Basic patterns",
                "completed": False,
            },
            {
                "name": "Plyometric Box Steps",
                "sets": 3,
                "reps": 8,
                "duration_seconds": 600,
                "purpose": "Landing mechanics & force absorption",
                "instructions": "Land softly on low box with bent knees and zero inward collapse.",
                "notes": "Low box, controlled landing",
                "completed": False,
            },
        ]
    else:
        items = [
            {
                "name": "Sport-Specific Drills",
                "sets": 4,
                "reps": 10,
                "duration_seconds": 900,
                "purpose": "Return-to-play reactive movement readiness",
                "instructions": "Progress sport-specific patterns under progressive intensity.",
                "notes": "Progressive intensity",
                "completed": False,
            },
            {
                "name": "Single Leg Hop Tests",
                "sets": 3,
                "reps": 5,
                "duration_seconds": 600,
                "purpose": "Limb Symmetry Index (>90% target)",
                "instructions": "Hop for distance and stick landing cleanly for 2 seconds.",
                "notes": "For distance and control",
                "completed": False,
            },
            {
                "name": "Full Squats with Load",
                "sets": 4,
                "reps": 8,
                "duration_seconds": 720,
                "purpose": "Peak lower-extremity strength restoration",
                "instructions": "Perform full-depth loaded squats with symmetric weight distribution.",
                "notes": "Progressive weight",
                "completed": False,
            },
            {
                "name": "Cutting and Pivoting",
                "sets": 3,
                "reps": 8,
                "duration_seconds": 600,
                "purpose": "Multi-directional deceleration & pivot stability",
                "instructions": "Execute 45° plant-and-cut maneuvers at controlled speed.",
                "notes": "Controlled speed",
                "completed": False,
            },
            {
                "name": "Return-to-Sport Simulation",
                "sets": 1,
                "reps": 1,
                "duration_seconds": 1800,
                "purpose": "Full training session endurance verification",
                "instructions": "Complete full supervised practice simulation with live telemetry.",
                "notes": "Full practice session",
                "completed": False,
            },
        ]
    return items


class ExerciseService:
    def __init__(self, db: PostgresDB):
        self.repo = ExerciseRepository(db)

    async def create_log(self, data: dict) -> dict:
        if "session_date" not in data or data["session_date"] is None:
            data["session_date"] = datetime.now(timezone.utc)
        exercises = []
        for item in data.get("exercises", []):
            item_dict = dict(item)
            if "completed" not in item_dict:
                item_dict["completed"] = False
            exercises.append(item_dict)
        data["exercises"] = exercises
        data["completed"] = bool(exercises) and all(bool(x.get("completed")) for x in exercises)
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
        log = await self.get_log(exercise_id)
        exercises = [dict(item, completed=True) for item in (log.get("exercises") or [])]
        return await self.repo.update(
            exercise_id,
            {"exercises": exercises, "completed": True},
        )

    async def toggle_exercise_item(
        self, exercise_id: str, item_index: int, completed: bool
    ) -> dict:
        """Toggle an individual exercise item inside `exercise_logs.exercises` JSONB."""
        log = await self.get_log(exercise_id)
        raw_items = list(log.get("exercises") or [])
        if item_index < 0 or item_index >= len(raw_items):
            raise ValidationError(f"Exercise item index {item_index} out of range (0..{len(raw_items) - 1})")

        updated_items = []
        for idx, raw in enumerate(raw_items):
            item = dict(raw)
            if idx == item_index:
                item["completed"] = bool(completed)
            elif "completed" not in item:
                item["completed"] = bool(log.get("completed", False))
            updated_items.append(item)

        all_done = len(updated_items) > 0 and all(bool(x.get("completed")) for x in updated_items)
        return await self.repo.update(
            exercise_id,
            {"exercises": updated_items, "completed": all_done},
        )

    async def acknowledge_prescription(self, exercise_id: str) -> dict:
        """Mark a therapist-prescribed plan pop-up as seen/acknowledged by the athlete."""
        await self.get_log(exercise_id)
        return await self.repo.update(
            exercise_id,
            {"acknowledged_by_athlete": True},
        )

    async def auto_generate_plan(
        self,
        athlete_id: str,
        recovery_week: int,
        study_group: Optional[str] = None,
    ) -> dict:
        """
        Generate and save an exercise plan for the current recovery week.
        """
        exercises = generate_exercise_plan(recovery_week)
        is_adaptive = study_group != "control"
        phase_label = (
            "Phase 1 • Early Post-Op"
            if recovery_week <= 2
            else "Phase 2 • Progressive ROM & Quad Control"
            if recovery_week <= 6
            else "Phase 3 • Strength & Proprioception"
            if recovery_week <= 12
            else "Phase 4 • Neuromuscular & Impact"
            if recovery_week <= 24
            else "Return to Sport • Readiness Protocol"
        )
        data = {
            "athlete_id": athlete_id,
            "exercises": exercises,
            "plan_title": phase_label,
            "session_date": datetime.now(timezone.utc),
            "auto_generated": True,
            "is_adaptive": is_adaptive,
            "study_group": study_group,
            "completed": False,
        }
        return await self.repo.create(data)
