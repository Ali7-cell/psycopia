"""
services/researcher_service.py — Researcher dashboard analytics & self-profile management.
"""

from __future__ import annotations

import logging

from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDB
from app.repositories.athlete_repo import AthleteRepository
from app.repositories.user_repo import UserRepository

logger = logging.getLogger(__name__)


class ResearcherService:
    def __init__(self, db: PostgresDB):
        self.db = db
        self.athlete_repo = AthleteRepository(db)
        self.user_repo = UserRepository(db)

    async def get_dashboard_metrics(self) -> dict:
        """Compute aggregate RCT study metrics and group comparisons from Neon Postgres."""
        athletes = await self.athlete_repo.find_all(limit=1000)
        total_athletes = len(athletes)

        intervention_athletes = [
            a for a in athletes if a.get("study_group") == "intervention"
        ]
        control_athletes = [
            a for a in athletes if a.get("study_group") == "control"
        ]
        unassigned_athletes = [
            a for a in athletes if a.get("study_group") not in ("intervention", "control")
        ]

        avg_recovery_week = (
            sum(a.get("recovery_week", 1) for a in athletes) / total_athletes
            if total_athletes > 0
            else 0.0
        )

        # Aggregate real group metrics via SQL
        group_rows = await self.db.fetch_all(
            """
            SELECT
                a.study_group,
                COUNT(DISTINCT a.id) AS athlete_count,
                COALESCE(AVG(ex_stats.adh), 0.0) AS avg_adherence,
                COALESCE(AVG(s_stats.avg_gs), 0.0) AS avg_gait_speed,
                COALESCE(AVG(s_stats.avg_sl), 0.0) AS avg_stride_length,
                COALESCE(AVG(p_stats.avg_pain), 0.0) AS avg_pain_level
            FROM athletes a
            LEFT JOIN LATERAL (
                SELECT (COUNT(*) FILTER (WHERE completed)::float / NULLIF(COUNT(*), 0)) * 100.0 AS adh
                FROM exercise_logs e WHERE e.athlete_id = a.id
            ) ex_stats ON TRUE
            LEFT JOIN LATERAL (
                SELECT AVG(gs) AS avg_gs, AVG(sl) AS avg_sl
                FROM sensor_data s WHERE s.athlete_id = a.id
            ) s_stats ON TRUE
            LEFT JOIN LATERAL (
                SELECT AVG(pain_level) AS avg_pain
                FROM pain_logs p WHERE p.athlete_id = a.id
            ) p_stats ON TRUE
            WHERE a.study_group IN ('intervention', 'control')
            GROUP BY a.study_group
            """
        )
        by_group = {r["study_group"]: r for r in group_rows}

        def _format_group(name: str, fallback_count: int) -> dict:
            r = by_group.get(name)
            if not r:
                return {
                    "count": fallback_count,
                    "avg_adherence": 0.0,
                    "avg_gait_speed": 0.0,
                    "avg_pain_level": 0.0,
                    "avg_stride_length": 0.0,
                }
            return {
                "count": int(r["athlete_count"]),
                "avg_adherence": round(float(r["avg_adherence"] or 0.0), 1),
                "avg_gait_speed": round(float(r["avg_gait_speed"] or 0.0), 2),
                "avg_pain_level": round(float(r["avg_pain_level"] or 0.0), 1),
                "avg_stride_length": round(float(r["avg_stride_length"] or 0.0), 2),
            }

        intervention_stats = _format_group("intervention", len(intervention_athletes))
        control_stats = _format_group("control", len(control_athletes))

        assigned_total = len(intervention_athletes) + len(control_athletes)
        all_adh = (
            (
                intervention_stats["avg_adherence"] * len(intervention_athletes)
                + control_stats["avg_adherence"] * len(control_athletes)
            )
            / assigned_total
            if assigned_total > 0
            else 0.0
        )

        # Weekly trend comparisons from real sensor_data & pain_logs grouped by athlete recovery_week
        gait_rows = await self.db.fetch_all(
            """
            SELECT
                a.recovery_week AS week_num,
                COALESCE(AVG(s.gs) FILTER (WHERE a.study_group = 'intervention'), 0.0) AS intervention,
                COALESCE(AVG(s.gs) FILTER (WHERE a.study_group = 'control'), 0.0) AS control
            FROM athletes a
            JOIN sensor_data s ON s.athlete_id = a.id
            WHERE a.study_group IN ('intervention', 'control')
            GROUP BY a.recovery_week
            ORDER BY a.recovery_week ASC
            LIMIT 12
            """
        )
        pain_rows = await self.db.fetch_all(
            """
            SELECT
                a.recovery_week AS week_num,
                COALESCE(AVG(p.pain_level) FILTER (WHERE a.study_group = 'intervention'), 0.0) AS intervention,
                COALESCE(AVG(p.pain_level) FILTER (WHERE a.study_group = 'control'), 0.0) AS control
            FROM athletes a
            JOIN pain_logs p ON p.athlete_id = a.id
            WHERE a.study_group IN ('intervention', 'control')
            GROUP BY a.recovery_week
            ORDER BY a.recovery_week ASC
            LIMIT 12
            """
        )

        return {
            "total_enrolled": total_athletes,
            "intervention_count": len(intervention_athletes),
            "control_count": len(control_athletes),
            "unassigned_count": len(unassigned_athletes),
            "average_adherence": round(all_adh, 1),
            "average_recovery_week": round(avg_recovery_week, 1),
            "group_comparisons": {
                "intervention": intervention_stats,
                "control": control_stats,
            },
            "gait_trend_comparison": [
                {
                    "week": f"W{r['week_num']}",
                    "intervention": round(float(r["intervention"]), 2),
                    "control": round(float(r["control"]), 2),
                }
                for r in gait_rows
            ],
            "pain_trend_comparison": [
                {
                    "week": f"W{r['week_num']}",
                    "intervention": round(float(r["intervention"]), 1),
                    "control": round(float(r["control"]), 1),
                }
                for r in pain_rows
            ],
        }

    async def update_profile(self, user_id: str, data: dict) -> dict:
        """Update researcher user profile details."""
        update_fields = {}
        if "full_name" in data and data["full_name"]:
            update_fields["full_name"] = data["full_name"]
        if "email" in data and data["email"]:
            update_fields["email"] = data["email"].lower().strip()

        if update_fields:
            return await self.user_repo.update(user_id, update_fields)

        user = await self.user_repo.find_by_id(user_id)
        if not user:
            raise NotFoundError("Researcher user not found")
        return user
