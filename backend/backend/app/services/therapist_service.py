"""
services/therapist_service.py — Therapist panel business logic:
real-time enriched roster, missed-session alerts, and live exercise/diet/plan prescriptions.
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Optional

from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDB
from app.repositories.athlete_repo import AthleteRepository
from app.repositories.exercise_repo import ExerciseRepository
from app.services.protocol_service import ProtocolService

logger = logging.getLogger(__name__)


def _week_to_phase(recovery_week: int) -> str:
    if recovery_week <= 2:
        return "phase_1"
    if recovery_week <= 6:
        return "phase_2"
    if recovery_week <= 12:
        return "phase_3"
    if recovery_week <= 24:
        return "phase_4"
    return "return_to_sport"


class TherapistService:
    def __init__(self, db: PostgresDB):
        self.db = db
        self.athlete_repo = AthleteRepository(db)
        self.exercise_repo = ExerciseRepository(db)
        self.protocol_service = ProtocolService(db)

    async def get_patients(self, therapist_id: str) -> list[dict]:
        """Return enriched assigned + unassigned enrolled athletes."""
        return await self.athlete_repo.find_by_therapist(therapist_id)

    async def get_patients_with_alerts(
        self, therapist_id: str
    ) -> list[dict]:
        """
        Return patients with missed-session alerts computed at query time.
        """
        patients = await self.athlete_repo.find_by_therapist(therapist_id)
        seven_days_ago = datetime.now(timezone.utc) - timedelta(days=7)

        enriched = []
        for patient in patients:
            athlete_id = str(patient["_id"])
            completed = await self.exercise_repo.count_completed_since(
                athlete_id, seven_days_ago
            )
            expected = 3
            missed = max(0, expected - completed)
            patient["missed_sessions"] = missed
            patient["needs_attention"] = (
                missed >= 2 or (patient.get("pain_severity") or 0) >= 7
            )
            enriched.append(patient)

        return enriched

    async def prescribe_plan(
        self,
        therapist_id: str,
        athlete_id: str,
        plan_title: str,
        exercises: list[dict],
        diet_plan: Optional[str] = None,
        clinical_notes: Optional[str] = None,
        recovery_week: Optional[int] = None,
        study_group: Optional[str] = None,
        replace_existing_exercises: bool = True,
    ) -> dict:
        """
        Prescribe specific exercises, sets/reps, rehab plan title, and diet/care notes
        for a patient. Links unassigned patients to this therapist, logs protocol audit
        history, and updates the athlete's active Rehab Plan with pop-up notification trigger.
        """
        patient = await self.athlete_repo.find_by_id(athlete_id)
        if patient is None:
            raise NotFoundError("Patient athlete profile not found")

        eff_week = int(recovery_week if recovery_week is not None else (patient.get("recovery_week") or 1))
        athlete_updates: dict = {}
        if not patient.get("assigned_therapist_id"):
            athlete_updates["assigned_therapist_id"] = therapist_id
        if diet_plan is not None:
            athlete_updates["diet_plan"] = diet_plan.strip() or None
        if recovery_week is not None:
            athlete_updates["recovery_week"] = eff_week
        if study_group is not None:
            athlete_updates["study_group"] = study_group

        if athlete_updates:
            await self.athlete_repo.update(athlete_id, athlete_updates)

        # Normalize prescribed exercise items
        normalized_items: list[dict] = []
        for ex in exercises:
            ex_dict = dict(ex)
            dur_sec = ex_dict.get("duration_seconds")
            if dur_sec is None and ex_dict.get("duration_minutes") is not None:
                dur_sec = int(ex_dict["duration_minutes"]) * 60
            purpose = ex_dict.get("purpose") or ex_dict.get("notes") or "Therapist prescribed target"
            instructions = (
                ex_dict.get("instructions")
                or ex_dict.get("notes")
                or clinical_notes
                or "Perform smoothly through pain-free range as prescribed by your physiotherapist."
            )
            normalized_items.append(
                {
                    "name": str(ex_dict["name"]).strip(),
                    "sets": int(ex_dict.get("sets") or 3),
                    "reps": int(ex_dict.get("reps") or 10),
                    "duration_seconds": int(dur_sec) if dur_sec is not None else 600,
                    "purpose": purpose,
                    "instructions": instructions,
                    "notes": instructions,
                    "completed": bool(ex_dict.get("completed", False)),
                }
            )

        # Upsert active protocol with immutable audit trail
        phase = _week_to_phase(eff_week)
        existing_protocols = await self.protocol_service.get_for_athlete(athlete_id, active_only=True)
        proto_notes = " | ".join(
            part for part in [
                f"Diet/Care: {diet_plan.strip()}" if diet_plan and diet_plan.strip() else "",
                clinical_notes.strip() if clinical_notes and clinical_notes.strip() else "",
            ]
            if part
        ) or None

        if existing_protocols:
            proto_id = str(existing_protocols[0]["id"])
            proto_items = normalized_items if normalized_items else (existing_protocols[0].get("exercises") or [])
            await self.protocol_service.update_protocol(
                protocol_id=proto_id,
                update_data={
                    "title": plan_title.strip(),
                    "phase": phase,
                    "exercises": proto_items,
                    "notes": proto_notes,
                },
                changed_by_user_id=therapist_id,
            )
        else:
            await self.protocol_service.create_protocol(
                data={
                    "athlete_id": athlete_id,
                    "title": plan_title.strip(),
                    "description": clinical_notes.strip() if clinical_notes else "Physiotherapist prescribed rehab plan",
                    "phase": phase,
                    "exercises": normalized_items,
                    "frequency_per_week": 5,
                    "duration_weeks": 4,
                    "notes": proto_notes,
                },
                therapist_id=therapist_id,
            )

        # Sync directly onto the athlete's active exercise_logs row so RehabPlanScreen
        # and AthleteDashboardScreen immediately show the new exercises + pop-up alert!
        existing_logs = await self.exercise_repo.find_by_athlete(athlete_id, limit=5)
        now = datetime.now(timezone.utc)

        if existing_logs:
            active_log = existing_logs[0]
            active_id = str(active_log["id"])
            if replace_existing_exercises and normalized_items:
                final_exercises = normalized_items
            elif normalized_items:
                current_items = [dict(x) for x in (active_log.get("exercises") or [])]
                final_exercises = current_items + normalized_items
            else:
                final_exercises = [dict(x) for x in (active_log.get("exercises") or [])]

            all_done = len(final_exercises) > 0 and all(bool(x.get("completed")) for x in final_exercises)
            active_plan = await self.exercise_repo.update(
                active_id,
                {
                    "plan_title": plan_title.strip(),
                    "exercises": final_exercises,
                    "diet_notes": diet_plan.strip() if diet_plan else active_log.get("diet_notes"),
                    "notes": clinical_notes.strip() if clinical_notes else active_log.get("notes"),
                    "prescribed_by_therapist": True,
                    "therapist_id": therapist_id,
                    "acknowledged_by_athlete": False,
                    "completed": all_done,
                    "session_date": now,
                },
            )
        else:
            from app.services.exercise_service import generate_exercise_plan

            final_exercises = normalized_items if normalized_items else generate_exercise_plan(eff_week)
            active_plan = await self.exercise_repo.create(
                {
                    "athlete_id": athlete_id,
                    "plan_title": plan_title.strip(),
                    "exercises": final_exercises,
                    "diet_notes": diet_plan.strip() if diet_plan else None,
                    "notes": clinical_notes.strip() if clinical_notes else None,
                    "prescribed_by_therapist": True,
                    "therapist_id": therapist_id,
                    "acknowledged_by_athlete": False,
                    "auto_generated": False,
                    "is_adaptive": True,
                    "study_group": study_group or patient.get("study_group"),
                    "completed": False,
                    "session_date": now,
                }
            )

        updated_patient = await self.athlete_repo.find_by_id(athlete_id)
        return {
            "patient": updated_patient,
            "prescribed_plan": active_plan,
        }
