"""
repositories/athlete_repo.py — PostgreSQL data access for the `athletes` table,
enriched with user details, latest pain severity/location, sensor telemetry,
active rehab/diet plan, and item-level adherence & recovery percentages.
"""

from __future__ import annotations

import logging
from typing import Any, Optional

from psycopg.errors import UniqueViolation

from app.core.exceptions import DatabaseError, DuplicateError, NotFoundError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)

_UPDATABLE_COLS = {
    "age",
    "gender",
    "sport",
    "injury_date",
    "surgery_date",
    "recovery_week",
    "pain_severity",
    "pain_locations",
    "injury_notes",
    "diet_plan",
    "assigned_therapist_id",
    "study_group",
    "fcm_device_token",
}

_ENRICHED_SELECT = """
SELECT
    a.*,
    u.full_name,
    u.email,
    u.phone,
    lp.pain_level AS latest_pain_level,
    lp.location AS latest_pain_location,
    lp.notes AS latest_pain_notes,
    ls.gs AS latest_gs,
    ls.sl AS latest_sl,
    ls.pa AS latest_pa,
    ls.sc AS latest_sc,
    ls.hr AS latest_hr,
    ls.emg AS latest_emg,
    le.id AS active_log_id,
    le.plan_title AS active_plan_title,
    le.diet_notes AS active_diet_notes,
    le.notes AS active_plan_notes,
    le.exercises AS active_exercises,
    le.prescribed_by_therapist AS active_prescribed,
    le.acknowledged_by_athlete AS active_acknowledged,
    pr.title AS active_protocol_title,
    pr.phase AS active_protocol_phase,
    ex_agg.total_sessions,
    ex_agg.completed_sessions,
    ex_agg.total_items,
    ex_agg.completed_items
FROM athletes a
JOIN users u ON u.id = a.user_id
LEFT JOIN LATERAL (
    SELECT p.pain_level, p.location, p.notes
    FROM pain_logs p
    WHERE p.athlete_id = a.id
    ORDER BY p.recorded_at DESC
    LIMIT 1
) lp ON TRUE
LEFT JOIN LATERAL (
    SELECT s.gs, s.sl, s.pa, s.sc, s.hr, s.emg
    FROM sensor_data s
    WHERE s.athlete_id = a.id
    ORDER BY s.ts DESC
    LIMIT 1
) ls ON TRUE
LEFT JOIN LATERAL (
    SELECT e.id, e.plan_title, e.diet_notes, e.notes, e.exercises,
           e.prescribed_by_therapist, e.acknowledged_by_athlete
    FROM exercise_logs e
    WHERE e.athlete_id = a.id
    ORDER BY e.prescribed_by_therapist DESC, e.session_date DESC
    LIMIT 1
) le ON TRUE
LEFT JOIN LATERAL (
    SELECT p2.title, p2.phase
    FROM protocols p2
    WHERE p2.athlete_id = a.id AND p2.is_active = TRUE
    ORDER BY p2.updated_at DESC
    LIMIT 1
) pr ON TRUE
LEFT JOIN LATERAL (
    SELECT
        COUNT(*) AS total_sessions,
        COUNT(*) FILTER (WHERE e2.completed) AS completed_sessions,
        COALESCE(
            SUM(
                CASE
                    WHEN jsonb_typeof(e2.exercises) = 'array' THEN jsonb_array_length(e2.exercises)
                    ELSE 0
                END
            ),
            0
        ) AS total_items,
        COALESCE(
            SUM(
                CASE
                    WHEN jsonb_typeof(e2.exercises) = 'array' AND jsonb_array_length(e2.exercises) > 0 THEN (
                        SELECT COUNT(*)
                        FROM jsonb_array_elements(e2.exercises) elem
                        WHERE CASE
                            WHEN (elem->>'completed') IS NOT NULL THEN (elem->>'completed')::boolean = TRUE
                            ELSE e2.completed
                        END
                    )
                    WHEN e2.completed THEN 1
                    ELSE 0
                END
            ),
            0
        ) AS completed_items
    FROM exercise_logs e2
    WHERE e2.athlete_id = a.id
) ex_agg ON TRUE
"""


def enrich_athlete_metrics(row: Optional[dict[str, Any]]) -> Optional[dict[str, Any]]:
    """Normalize and compute deterministic adherence, recovery %, remaining %, and status."""
    if row is None:
        return None

    out = dict(row)
    pain_val = (
        out.get("latest_pain_level")
        if out.get("latest_pain_level") is not None
        else out.get("pain_severity")
    )
    pain_loc = out.get("latest_pain_location") or out.get("pain_locations")
    diet = out.get("diet_plan") or out.get("active_diet_notes")

    total_items = int(out.get("total_items") or 0)
    completed_items = int(out.get("completed_items") or 0)
    adherence_pct = round((completed_items / total_items) * 100) if total_items > 0 else 0

    week = int(out.get("recovery_week") or 1)
    week_component = min(week / 12.0, 1.0) * 35.0
    adherence_component = adherence_pct * 0.45
    if pain_val is not None:
        pain_int = max(0, min(10, int(pain_val)))
        pain_component = ((10 - pain_int) / 10.0) * 20.0
    else:
        pain_int = 0
        pain_component = adherence_pct * 0.20

    progress_pct = max(0, min(100, round(week_component + adherence_component + pain_component)))
    remaining_pct = 100 - progress_pct

    if pain_val is not None and int(pain_val) >= 7:
        status = "needs_attention"
    elif total_items > 0 and adherence_pct < 40 and week >= 2:
        status = "needs_attention"
    elif progress_pct >= 80 and (pain_val is None or int(pain_val) <= 3):
        status = "near_recovery"
    else:
        status = "in_progress"

    protocol_label = (
        out.get("active_protocol_title")
        or out.get("active_plan_title")
        or out.get("sport")
        or "ACL Rehabilitation"
    )

    out["pain_severity"] = int(pain_val) if pain_val is not None else None
    out["pain_score"] = pain_int
    out["painRating"] = pain_int
    out["pain_locations"] = pain_loc
    out["pain_location"] = pain_loc
    out["diet_plan"] = diet
    out["total_exercises"] = total_items
    out["completed_exercises"] = completed_items
    out["adherence_percent"] = adherence_pct
    out["adherencePercent"] = adherence_pct
    out["progress_percent"] = progress_pct
    out["progressPercent"] = progress_pct
    out["remaining_percent"] = remaining_pct
    out["remainingPercent"] = remaining_pct
    out["status"] = status
    out["protocol"] = protocol_label
    return out


class AthleteRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def find_by_id(self, athlete_id: str) -> Optional[dict]:
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            row = await self.db.fetch_one(
                f"{_ENRICHED_SELECT} WHERE a.id = %s LIMIT 1",
                (aid,),
            )
            return enrich_athlete_metrics(row)
        except Exception as exc:
            logger.exception("DB error in athlete find_by_id")
            raise DatabaseError() from exc

    async def find_by_user_id(self, user_id: str) -> Optional[dict]:
        uid = validate_uuid(user_id, "user ID")
        try:
            row = await self.db.fetch_one(
                f"{_ENRICHED_SELECT} WHERE a.user_id = %s LIMIT 1",
                (uid,),
            )
            return enrich_athlete_metrics(row)
        except Exception as exc:
            logger.exception("DB error in athlete find_by_user_id")
            raise DatabaseError() from exc

    async def find_by_therapist(self, therapist_id: str) -> list[dict]:
        """
        Return all athletes assigned to this therapist PLUS unassigned enrolled
        athletes so self-registered athletes immediately appear on the roster.
        """
        tid = validate_uuid(therapist_id, "therapist ID")
        try:
            rows = await self.db.fetch_all(
                f"""
                {_ENRICHED_SELECT}
                WHERE a.assigned_therapist_id = %s OR a.assigned_therapist_id IS NULL
                ORDER BY (a.assigned_therapist_id = %s) DESC, a.updated_at DESC
                LIMIT 500
                """,
                (tid, tid),
            )
            return [r for r in (enrich_athlete_metrics(row) for row in rows) if r is not None]
        except Exception as exc:
            logger.exception("DB error in find_by_therapist")
            raise DatabaseError() from exc

    async def find_all(self, limit: int = 500, skip: int = 0) -> list[dict]:
        """Return all athletes (for study aggregates and exports) with live metrics."""
        try:
            rows = await self.db.fetch_all(
                f"""
                {_ENRICHED_SELECT}
                ORDER BY a.created_at DESC
                LIMIT %s OFFSET %s
                """,
                (limit, skip),
            )
            return [r for r in (enrich_athlete_metrics(row) for row in rows) if r is not None]
        except Exception as exc:
            logger.exception("DB error in athlete find_all")
            raise DatabaseError() from exc

    async def create(self, athlete_data: dict) -> dict:
        uid = validate_uuid(athlete_data["user_id"], "user ID")
        tid = (
            validate_uuid(athlete_data["assigned_therapist_id"], "therapist ID")
            if athlete_data.get("assigned_therapist_id")
            else None
        )
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO athletes (
                    user_id, age, gender, sport, injury_date, surgery_date,
                    recovery_week, pain_severity, pain_locations, injury_notes,
                    diet_plan, assigned_therapist_id, study_group, fcm_device_token
                )
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                RETURNING *
                """,
                (
                    uid,
                    athlete_data.get("age"),
                    athlete_data.get("gender"),
                    athlete_data.get("sport"),
                    athlete_data.get("injury_date") or None,
                    athlete_data.get("surgery_date") or None,
                    athlete_data.get("recovery_week", 1),
                    athlete_data.get("pain_severity"),
                    athlete_data.get("pain_locations"),
                    athlete_data.get("injury_notes"),
                    athlete_data.get("diet_plan"),
                    tid,
                    athlete_data.get("study_group"),
                    athlete_data.get("fcm_device_token"),
                ),
            )
            if row and row.get("id"):
                enriched = await self.find_by_id(str(row["id"]))
                if enriched:
                    return enriched
            return row  # type: ignore[return-value]
        except UniqueViolation as exc:
            raise DuplicateError("Athlete profile already exists for this user") from exc
        except Exception as exc:
            logger.exception("DB error in athlete create")
            raise DatabaseError() from exc

    async def update(self, athlete_id: str, update_data: dict) -> dict:
        aid = validate_uuid(athlete_id, "athlete ID")
        fields = {k: v for k, v in update_data.items() if k in _UPDATABLE_COLS}
        if "assigned_therapist_id" in fields and fields["assigned_therapist_id"] is not None:
            fields["assigned_therapist_id"] = validate_uuid(
                fields["assigned_therapist_id"], "therapist ID"
            )
        if not fields:
            existing = await self.find_by_id(athlete_id)
            if existing is None:
                raise NotFoundError("Athlete not found")
            return existing

        set_clauses = [f"{col} = %s" for col in fields]
        set_clauses.append("updated_at = now()")
        params = list(fields.values()) + [aid]

        try:
            row = await self.db.fetch_one(
                f"UPDATE athletes SET {', '.join(set_clauses)} WHERE id = %s RETURNING id",
                params,
            )
            if row is None:
                raise NotFoundError("Athlete not found")
            enriched = await self.find_by_id(athlete_id)
            if enriched is None:
                raise NotFoundError("Athlete not found")
            return enriched
        except NotFoundError:
            raise
        except Exception as exc:
            logger.exception("DB error in athlete update")
            raise DatabaseError() from exc

    async def update_fcm_token(self, athlete_id: str, device_token: str) -> None:
        """Register/update FCM device token for push notifications."""
        aid = validate_uuid(athlete_id, "athlete ID")
        try:
            count = await self.db.execute(
                """
                UPDATE athletes
                SET fcm_device_token = %s, updated_at = now()
                WHERE id = %s
                """,
                (device_token, aid),
            )
            if count == 0:
                raise NotFoundError("Athlete not found")
        except NotFoundError:
            raise
        except Exception as exc:
            logger.exception("DB error in update_fcm_token")
            raise DatabaseError() from exc

    async def get_athletes_with_fcm_tokens(self) -> list[dict]:
        """Return all athletes that have a non-empty FCM device token."""
        try:
            return await self.db.fetch_all(
                """
                SELECT id, user_id, fcm_device_token
                FROM athletes
                WHERE fcm_device_token IS NOT NULL AND fcm_device_token <> ''
                LIMIT 500
                """
            )
        except Exception as exc:
            logger.exception("DB error in get_athletes_with_fcm_tokens")
            raise DatabaseError() from exc
