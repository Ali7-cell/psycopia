"""
services/report_service.py — CSV export (streaming) + PDF report generation.

CSV: streams via StreamingResponse for large datasets.
PDF: basic via reportlab, handles empty datasets gracefully.
"""

from __future__ import annotations

import csv
import io
import logging
from datetime import datetime

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle
from reportlab.lib.styles import getSampleStyleSheet

from app.db.postgres import PostgresDB

from app.repositories.athlete_repo import AthleteRepository
from app.repositories.assessment_repo import AssessmentRepository
from app.repositories.exercise_repo import ExerciseRepository
from app.repositories.pain_repo import PainRepository
from app.repositories.sensor_repo import SensorRepository

logger = logging.getLogger(__name__)


class ReportService:
    def __init__(self, db: PostgresDB):
        self.sensor_repo = SensorRepository(db)
        self.exercise_repo = ExerciseRepository(db)
        self.pain_repo = PainRepository(db)
        self.athlete_repo = AthleteRepository(db)
        self.assessment_repo = AssessmentRepository(db)

    # ── CSV Export (streaming) ───────────────────────────────

    async def generate_sensor_csv(self, athlete_id: str):
        """
        Async generator that yields sensor CSV rows for streaming.
        Does NOT load everything into memory.
        """
        yield "timestamp,gait_speed,step_count,stride_length,posture_angle,heart_rate,emg,received_at\n"

        skip = 0
        batch_size = 200
        while True:
            rows = await self.sensor_repo.find_by_athlete(
                athlete_id, limit=batch_size, skip=skip
            )
            if not rows:
                break
            for row in rows:
                emg_str = ";".join(str(x) for x in row.get("emg", [])) if row.get("emg") else ""
                line = (
                    f"{row.get('ts', '')},{row.get('gs', '')},"
                    f"{row.get('sc', '')},{row.get('sl', '')},"
                    f"{row.get('pa', '')},{row.get('hr', '')},"
                    f"\"{emg_str}\",{row.get('received_at', '')}\n"
                )
                yield line
            skip += batch_size

    async def generate_study_csv(self):
        """
        Async generator that yields full study dataset rows for SPSS analysis.
        Includes athlete demographics, study group, sensor averages, pain averages,
        adherence rates, and clinical assessments.
        """
        headers = (
            "athlete_id,user_id,age,gender,sport,study_group,recovery_week,"
            "total_sensor_packets,avg_gait_speed,avg_stride_length,avg_pain_level,"
            "adherence_rate,latest_assessment_type,latest_assessment_score\n"
        )
        yield headers

        athletes = await self.athlete_repo.find_all(limit=1000)
        for ath in athletes:
            ath_id = str(ath["_id"])
            study_group = ath.get("study_group") or "unassigned"

            # Compute sensor aggregates
            sensors = await self.sensor_repo.find_by_athlete(ath_id, limit=500)
            total_packets = len(sensors)
            avg_gs = (
                sum(s.get("gs", 0.0) for s in sensors) / total_packets
                if total_packets > 0
                else 0.0
            )
            avg_sl = (
                sum(s.get("sl", 0.0) for s in sensors) / total_packets
                if total_packets > 0
                else 0.0
            )

            # Compute pain average
            pain_logs = await self.pain_repo.find_by_athlete(ath_id, limit=100)
            avg_pain = (
                sum(p.get("pain_level", 0.0) for p in pain_logs) / len(pain_logs)
                if pain_logs
                else 0.0
            )

            # Compute adherence from exercise logs
            exercises = await self.exercise_repo.find_by_athlete(ath_id, limit=100)
            completed_ex = sum(1 for e in exercises if e.get("completed", False))
            adherence = (
                (completed_ex / len(exercises)) * 100.0 if exercises else 0.0
            )

            # Latest assessment
            assessments = await self.assessment_repo.find_by_athlete(ath_id, limit=1)
            latest_type = (
                assessments[0].get("assessment_type", "") if assessments else ""
            )
            latest_score = (
                str(assessments[0].get("score", "")) if assessments else ""
            )

            row = (
                f"{ath_id},{ath.get('user_id', '')},{ath.get('age', '')},"
                f"{ath.get('gender', '')},{ath.get('sport', '')},{study_group},"
                f"{ath.get('recovery_week', 1)},{total_packets},"
                f"{avg_gs:.2f},{avg_sl:.2f},{avg_pain:.1f},{adherence:.1f},"
                f"{latest_type},{latest_score}\n"
            )
            yield row

    # ── PDF Report ───────────────────────────────────────────

    async def generate_athlete_pdf(self, athlete_id: str) -> bytes:
        """
        Generate a basic PDF report for an athlete.
        Handles empty datasets gracefully (returns a report saying "no data").
        """
        buffer = io.BytesIO()
        doc = SimpleDocTemplate(buffer, pagesize=A4)
        styles = getSampleStyleSheet()
        elements = []

        # Title
        elements.append(
            Paragraph(f"ACL Rehab Report — Athlete {athlete_id}", styles["Title"])
        )
        elements.append(
            Paragraph(
                f"Generated: {datetime.utcnow().strftime('%Y-%m-%d %H:%M UTC')}",
                styles["Normal"],
            )
        )
        elements.append(Spacer(1, 10 * mm))

        # Sensor data summary
        sensor_data = await self.sensor_repo.find_by_athlete(
            athlete_id, limit=50
        )
        if sensor_data:
            elements.append(
                Paragraph("Recent Sensor Data (last 50 readings)", styles["Heading2"])
            )
            table_data = [["Timestamp", "Gait Speed", "Step Count", "Stride Len", "Posture"]]
            for row in sensor_data:
                table_data.append([
                    str(row.get("ts", "")),
                    f"{row.get('gs', 0):.2f}",
                    str(row.get("sc", "")),
                    f"{row.get('sl', 0):.2f}",
                    f"{row.get('pa', 0):.1f}°",
                ])
            table = Table(table_data)
            table.setStyle(TableStyle([
                ("BACKGROUND", (0, 0), (-1, 0), colors.grey),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.whitesmoke),
                ("GRID", (0, 0), (-1, -1), 0.5, colors.black),
                ("FONTSIZE", (0, 0), (-1, -1), 8),
            ]))
            elements.append(table)
        else:
            elements.append(
                Paragraph("No sensor data recorded yet.", styles["Normal"])
            )

        elements.append(Spacer(1, 10 * mm))

        # Pain log summary
        pain_logs = await self.pain_repo.find_by_athlete(athlete_id, limit=20)
        if pain_logs:
            elements.append(
                Paragraph("Recent Pain Logs", styles["Heading2"])
            )
            pain_table = [["Date", "Pain Level", "Location", "Notes"]]
            for log in pain_logs:
                pain_table.append([
                    str(log.get("recorded_at", ""))[:10],
                    str(log.get("pain_level", "")),
                    log.get("location", ""),
                    (log.get("notes", "") or "")[:50],
                ])
            table = Table(pain_table)
            table.setStyle(TableStyle([
                ("BACKGROUND", (0, 0), (-1, 0), colors.grey),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.whitesmoke),
                ("GRID", (0, 0), (-1, -1), 0.5, colors.black),
                ("FONTSIZE", (0, 0), (-1, -1), 8),
            ]))
            elements.append(table)
        else:
            elements.append(
                Paragraph("No pain logs recorded yet.", styles["Normal"])
            )

        doc.build(elements)
        return buffer.getvalue()
