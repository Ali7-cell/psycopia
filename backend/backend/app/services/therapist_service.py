"""
services/therapist_service.py — Therapist panel business logic.

Patient list is ALWAYS scoped to the therapist's assigned patients.
Missed-session alerts are computed at query time (not stale flags).
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone

from app.db.postgres import PostgresDB

from app.repositories.athlete_repo import AthleteRepository
from app.repositories.exercise_repo import ExerciseRepository

logger = logging.getLogger(__name__)


class TherapistService:
    def __init__(self, db: PostgresDB):
        self.athlete_repo = AthleteRepository(db)
        self.exercise_repo = ExerciseRepository(db)

    async def get_patients(self, therapist_id: str) -> list[dict]:
        """Return only patients assigned to THIS therapist."""
        return await self.athlete_repo.find_by_therapist(therapist_id)

    async def get_patients_with_alerts(
        self, therapist_id: str
    ) -> list[dict]:
        """
        Return patients with missed-session alerts.

        Alert: patient missed 2+ sessions in the last 7 days.
        Computed at query time — not a stored flag that can go stale.
        """
        patients = await self.athlete_repo.find_by_therapist(therapist_id)
        seven_days_ago = datetime.now(timezone.utc) - timedelta(days=7)

        enriched = []
        for patient in patients:
            athlete_id = str(patient["_id"])
            completed = await self.exercise_repo.count_completed_since(
                athlete_id, seven_days_ago
            )
            # Expect at least 3 sessions per week (configurable)
            expected = 3
            missed = max(0, expected - completed)
            patient["missed_sessions"] = missed
            patient["needs_attention"] = missed >= 2
            enriched.append(patient)

        return enriched
