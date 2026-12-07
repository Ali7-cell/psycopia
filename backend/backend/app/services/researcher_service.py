"""
services/researcher_service.py — Researcher dashboard analytics & self-profile management.
Computes live sensor, pain, and item-level adherence metrics across all enrolled athletes.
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
        """Compute aggregate RCT study metrics, cohort telemetry, and group comparisons."""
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
            sum(int(a.get("recovery_week") or 1) for a in athletes) / total_athletes
            if total_athletes > 0
            else 0.0
        )
        overall_adherence = (
            sum(float(a.get("adherence_percent") or 0.0) for a in athletes) / total_athletes
            if total_athletes > 0
            else 0.0
        )
        overall_progress = (
            sum(float(a.get("progress_percent") or 0.0) for a in athletes) / total_athletes
            if total_athletes > 0
            else 0.0
        )

        # Cohort-wide sensor & pain summary (across ALL athletes, including unassigned)
        cohort_row = await self.db.fetch_one(
            """
            SELECT
                (SELECT COUNT(*) FROM sensor_data) AS total_sensor_packets,
                COALESCE((SELECT AVG(gs) FROM sensor_data), 0.0) AS cohort_avg_gs,
                COALESCE((SELECT MAX(gs) FROM sensor_data), 0.0) AS cohort_max_gs,
                COALESCE((SELECT AVG(sl) FROM sensor_data), 0.0) AS cohort_avg_sl,
                COALESCE((SELECT AVG(pa) FROM sensor_data), 0.0) AS cohort_avg_pa,
                COALESCE((SELECT AVG(pain_level) FROM pain_logs), 0.0) AS cohort_avg_pain
            """
        ) or {}

        def _compute_arm_stats(arm_athletes: list[dict], arm_name: str) -> dict:
            cnt = len(arm_athletes)
            if cnt == 0:
                return {
                    "count": 0,
                    "avg_adherence": 0.0,
                    "avg_gait_speed": 0.0,
                    "avg_pain_level": 0.0,
                    "avg_stride_length": 0.0,
                    "avg_posture_angle": 0.0,
                    "avg_progress": 0.0,
                }
            avg_adh = sum(float(a.get("adherence_percent") or 0.0) for a in arm_athletes) / cnt
            avg_prog = sum(float(a.get("progress_percent") or 0.0) for a in arm_athletes) / cnt
            gs_vals = [float(a["latest_gs"]) for a in arm_athletes if a.get("latest_gs") is not None]
            sl_vals = [float(a["latest_sl"]) for a in arm_athletes if a.get("latest_sl") is not None]
            pa_vals = [float(a["latest_pa"]) for a in arm_athletes if a.get("latest_pa") is not None]
            pain_vals = [float(a["pain_severity"]) for a in arm_athletes if a.get("pain_severity") is not None]
            return {
                "count": cnt,
                "avg_adherence": round(avg_adh, 1),
                "avg_gait_speed": round(sum(gs_vals) / len(gs_vals), 2) if gs_vals else 0.0,
                "avg_pain_level": round(sum(pain_vals) / len(pain_vals), 1) if pain_vals else 0.0,
                "avg_stride_length": round(sum(sl_vals) / len(sl_vals), 2) if sl_vals else 0.0,
                "avg_posture_angle": round(sum(pa_vals) / len(pa_vals), 1) if pa_vals else 0.0,
                "avg_progress": round(avg_prog, 1),
            }

        intervention_stats = _compute_arm_stats(intervention_athletes, "intervention")
        control_stats = _compute_arm_stats(control_athletes, "control")

        # Weekly trend comparisons from real sensor_data & pain_logs
        gait_rows = await self.db.fetch_all(
            """
            SELECT
                a.recovery_week AS week_num,
                COALESCE(AVG(s.gs) FILTER (WHERE a.study_group = 'intervention'), AVG(s.gs), 0.0) AS intervention,
                COALESCE(AVG(s.gs) FILTER (WHERE a.study_group = 'control'), 0.0) AS control
            FROM athletes a
            JOIN sensor_data s ON s.athlete_id = a.id
            GROUP BY a.recovery_week
            ORDER BY a.recovery_week ASC
            LIMIT 12
            """
        )
        pain_rows = await self.db.fetch_all(
            """
            SELECT
                a.recovery_week AS week_num,
                COALESCE(AVG(p.pain_level) FILTER (WHERE a.study_group = 'intervention'), AVG(p.pain_level), 0.0) AS intervention,
                COALESCE(AVG(p.pain_level) FILTER (WHERE a.study_group = 'control'), 0.0) AS control
            FROM athletes a
            JOIN pain_logs p ON p.athlete_id = a.id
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
            "average_adherence": round(overall_adherence, 1),
            "average_progress": round(overall_progress, 1),
            "average_recovery_week": round(avg_recovery_week, 1),
            "cohort_telemetry": {
                "total_sensor_packets": int(cohort_row.get("total_sensor_packets") or 0),
                "avg_gait_speed": round(float(cohort_row.get("cohort_avg_gs") or 0.0), 2),
                "max_gait_speed": round(float(cohort_row.get("cohort_max_gs") or 0.0), 2),
                "avg_stride_length": round(float(cohort_row.get("cohort_avg_sl") or 0.0), 2),
                "avg_posture_angle": round(float(cohort_row.get("cohort_avg_pa") or 0.0), 1),
                "avg_pain_level": round(float(cohort_row.get("cohort_avg_pain") or 0.0), 1),
            },
            "group_comparisons": {
                "intervention": intervention_stats,
                "control": control_stats,
            },
            "gait_trend_comparison": [
                {
                    "week": f"W{r['week_num']}",
                    "intervention": round(float(r["intervention"] or 0.0), 2),
                    "control": round(float(r["control"] or 0.0), 2),
                }
                for r in gait_rows
            ],
            "pain_trend_comparison": [
                {
                    "week": f"W{r['week_num']}",
                    "intervention": round(float(r["intervention"] or 0.0), 1),
                    "control": round(float(r["control"] or 0.0), 1),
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
