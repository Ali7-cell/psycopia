"""
services/report_service.py — Production CSV exports (streaming, RFC-4180 safe)
and Clinical / Research PDF dossiers (single-patient & combined all-patients caseload).
"""

from __future__ import annotations

import csv
import io
import logging
from datetime import datetime, timezone
from typing import Any, Optional
from xml.sax.saxutils import escape

import anyio
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import (
    PageBreak,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

from app.db.postgres import PostgresDB
from app.repositories.assessment_repo import AssessmentRepository
from app.repositories.athlete_repo import AthleteRepository
from app.repositories.exercise_repo import ExerciseRepository
from app.repositories.pain_repo import PainRepository
from app.repositories.sensor_repo import SensorRepository

logger = logging.getLogger(__name__)

_NAVY = colors.HexColor("#072436")
_TEAL = colors.HexColor("#0D9488")
_SLATE_BG = colors.HexColor("#F8FAFC")
_BORDER = colors.HexColor("#CBD5E1")


def _csv_line(values: list[Any]) -> str:
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n")
    writer.writerow(["" if v is None else v for v in values])
    return buf.getvalue()


def _format_emg(val: Any) -> str:
    if val is None:
        return ""
    if isinstance(val, (list, tuple)):
        return ";".join(str(x) for x in val)
    return str(val)


def _safe(val: Any, default: str = "N/A") -> str:
    if val is None:
        return escape(default)
    s = str(val).strip()
    return escape(s) if s else escape(default)


class ReportService:
    def __init__(self, db: PostgresDB):
        self.db = db
        self.sensor_repo = SensorRepository(db)
        self.exercise_repo = ExerciseRepository(db)
        self.pain_repo = PainRepository(db)
        self.athlete_repo = AthleteRepository(db)
        self.assessment_repo = AssessmentRepository(db)

    # ── CSV Export (streaming) ───────────────────────────────

    async def generate_sensor_csv(self, athlete_id: str):
        """
        Async generator yielding raw timestamped BLE sensor packets for an athlete.
        """
        yield _csv_line([
            "timestamp_unix",
            "gait_speed_ms",
            "step_count",
            "stride_length_m",
            "posture_angle_deg",
            "heart_rate_bpm",
            "emg_mv",
            "received_at_utc",
        ])

        skip = 0
        batch_size = 200
        while True:
            rows = await self.sensor_repo.find_by_athlete(
                athlete_id, limit=batch_size, skip=skip
            )
            if not rows:
                break
            for row in rows:
                yield _csv_line([
                    row.get("ts"),
                    row.get("gs"),
                    row.get("sc"),
                    row.get("sl"),
                    row.get("pa"),
                    row.get("hr"),
                    _format_emg(row.get("emg")),
                    row.get("received_at"),
                ])
            skip += batch_size

    async def generate_study_csv(self):
        """
        Async generator yielding full study cohort dataset rows for Researcher
        statistical calculation (SPSS, R, Python, Excel).
        """
        yield _csv_line([
            "athlete_id",
            "user_id",
            "full_name",
            "email",
            "age",
            "gender",
            "sport_condition",
            "study_group",
            "recovery_week",
            "recovery_progress_pct",
            "recovery_remaining_pct",
            "adherence_rate",
            "completed_exercises",
            "total_exercises",
            "latest_pain_severity",
            "avg_pain_level",
            "pain_locations",
            "total_sensor_packets",
            "avg_gait_speed",
            "max_gait_speed",
            "avg_stride_length",
            "avg_posture_angle",
            "min_posture_angle",
            "max_posture_angle",
            "max_step_count",
            "avg_heart_rate",
            "avg_emg",
            "diet_plan",
            "latest_assessment_type",
            "latest_assessment_score",
        ])

        athletes = await self.athlete_repo.find_all(limit=1000)
        for ath in athletes:
            ath_id = str(ath["_id"])
            study_group = ath.get("study_group") or "unassigned"

            sensors = await self.sensor_repo.find_by_athlete(ath_id, limit=1000)
            total_packets = len(sensors)
            gs_list = [float(s["gs"]) for s in sensors if s.get("gs") is not None]
            sl_list = [float(s["sl"]) for s in sensors if s.get("sl") is not None]
            pa_list = [float(s["pa"]) for s in sensors if s.get("pa") is not None]
            sc_list = [int(s["sc"]) for s in sensors if s.get("sc") is not None]
            hr_list = [float(s["hr"]) for s in sensors if s.get("hr") is not None]
            emg_list = [
                float(s["emg"])
                for s in sensors
                if isinstance(s.get("emg"), (int, float))
            ]

            avg_gs = sum(gs_list) / len(gs_list) if gs_list else 0.0
            max_gs = max(gs_list) if gs_list else 0.0
            avg_sl = sum(sl_list) / len(sl_list) if sl_list else 0.0
            avg_pa = sum(pa_list) / len(pa_list) if pa_list else 0.0
            min_pa = min(pa_list) if pa_list else 0.0
            max_pa = max(pa_list) if pa_list else 0.0
            max_sc = max(sc_list) if sc_list else 0
            avg_hr = f"{(sum(hr_list) / len(hr_list)):.1f}" if hr_list else ""
            avg_emg = f"{(sum(emg_list) / len(emg_list)):.2f}" if emg_list else ""

            pain_logs = await self.pain_repo.find_by_athlete(ath_id, limit=100)
            avg_pain = (
                sum(float(p.get("pain_level", 0.0)) for p in pain_logs) / len(pain_logs)
                if pain_logs
                else float(ath.get("pain_severity") or 0.0)
            )

            assessments = await self.assessment_repo.find_by_athlete(ath_id, limit=1)
            latest_type = assessments[0].get("assessment_type", "") if assessments else ""
            latest_score = assessments[0].get("score", "") if assessments else ""

            yield _csv_line([
                ath_id,
                ath.get("user_id", ""),
                ath.get("full_name", ""),
                ath.get("email", ""),
                ath.get("age", ""),
                ath.get("gender", ""),
                ath.get("sport", ""),
                study_group,
                ath.get("recovery_week", 1),
                ath.get("progress_percent", 0),
                ath.get("remaining_percent", 100),
                f"{float(ath.get('adherence_percent') or 0.0):.1f}",
                ath.get("completed_exercises", 0),
                ath.get("total_exercises", 0),
                ath.get("pain_severity") if ath.get("pain_severity") is not None else "",
                f"{avg_pain:.1f}",
                ath.get("pain_locations") or "",
                total_packets,
                f"{avg_gs:.2f}",
                f"{max_gs:.2f}",
                f"{avg_sl:.2f}",
                f"{avg_pa:.1f}",
                f"{min_pa:.1f}",
                f"{max_pa:.1f}",
                max_sc,
                avg_hr,
                avg_emg,
                ath.get("diet_plan") or "",
                latest_type,
                latest_score,
            ])

    # ── Single-Patient Clinical & Sensor PDF ─────────────────

    async def generate_athlete_pdf(self, athlete_id: str) -> bytes:
        """
        Generate a complete clinical & sensor telemetry PDF dossier for an athlete.
        Handles empty or partial datasets gracefully without crashing.
        """
        athlete = await self.athlete_repo.find_by_id(athlete_id)
        sensor_data = await self.sensor_repo.find_by_athlete(athlete_id, limit=40)
        pain_logs = await self.pain_repo.find_by_athlete(athlete_id, limit=15)
        exercise_logs = await self.exercise_repo.find_by_athlete(athlete_id, limit=5)
        assessments = await self.assessment_repo.find_by_athlete(athlete_id, limit=10)

        def _build_pdf() -> bytes:
            buffer = io.BytesIO()
            doc = SimpleDocTemplate(
                buffer,
                pagesize=A4,
                leftMargin=15 * mm,
                rightMargin=15 * mm,
                topMargin=15 * mm,
                bottomMargin=15 * mm,
            )
            styles = getSampleStyleSheet()
            title_style = ParagraphStyle(
                "DocTitle",
                parent=styles["Title"],
                textColor=_NAVY,
                fontSize=18,
                alignment=0,
                spaceAfter=4,
            )
            sub_style = ParagraphStyle(
                "DocSub",
                parent=styles["Normal"],
                textColor=colors.HexColor("#475569"),
                fontSize=9,
                spaceAfter=10,
            )
            h2_style = ParagraphStyle(
                "SecHead",
                parent=styles["Heading2"],
                textColor=_NAVY,
                fontSize=12,
                spaceBefore=10,
                spaceAfter=6,
            )
            cell_style = ParagraphStyle(
                "CellText",
                parent=styles["Normal"],
                fontSize=8.5,
                leading=11,
                textColor=_NAVY,
            )

            elements: list[Any] = []
            gen_ts = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
            ath_name = (athlete or {}).get("full_name") or f"Athlete {athlete_id[:8]}"

            elements.append(Paragraph(f"Psycopia ACL Rehabilitation — Patient Dossier", title_style))
            elements.append(
                Paragraph(
                    f"Patient: <b>{_safe(ath_name)}</b> &nbsp;|&nbsp; ID: {_safe(athlete_id)} &nbsp;|&nbsp; Generated: {gen_ts}",
                    sub_style,
                )
            )

            # 1. Patient Profile & Recovery Summary
            elements.append(Paragraph("1. Patient Profile & Recovery Status", h2_style))
            if athlete:
                prog = athlete.get("progress_percent", 0)
                rem = athlete.get("remaining_percent", 100)
                adh = athlete.get("adherence_percent", 0)
                pain_sev = (
                    f"{athlete['pain_severity']}/10"
                    if athlete.get("pain_severity") is not None
                    else "Not logged yet"
                )
                profile_rows = [
                    ["Full Name", _safe(athlete.get("full_name")), "Email", _safe(athlete.get("email"))],
                    ["Phone", _safe(athlete.get("phone"), "Not set"), "Age / Gender", f"{_safe(athlete.get('age'), '—')} / {_safe(athlete.get('gender'), '—')}"],
                    ["Condition / Sport", _safe(athlete.get("sport"), "ACL Rehabilitation"), "Recovery Week", f"Week {athlete.get('recovery_week', 1)}"],
                    ["Recovery Completed", f"{prog}%", "Recovery Remaining", f"{rem}%"],
                    ["Exercise Adherence", f"{adh}% ({athlete.get('completed_exercises', 0)}/{athlete.get('total_exercises', 0)} items)", "Study Arm", _safe(athlete.get("study_group"), "Unassigned")],
                    ["Pain Severity", _safe(pain_sev), "Pain Locations", Paragraph(_safe(athlete.get("pain_locations"), "None reported"), cell_style)],
                    ["Diet & Care Plan", Paragraph(_safe(athlete.get("diet_plan"), "Standard post-op hydration & protein protocol"), cell_style), "", ""],
                ]
                p_table = Table(profile_rows, colWidths=[35 * mm, 55 * mm, 35 * mm, 55 * mm])
                p_table.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (0, -1), _SLATE_BG),
                    ("BACKGROUND", (2, 0), (2, -2), _SLATE_BG),
                    ("SPAN", (1, 6), (3, 6)),
                    ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                    ("FONTNAME", (2, 0), (2, -2), "Helvetica-Bold"),
                    ("FONTSIZE", (0, 0), (-1, -1), 8.5),
                    ("TEXTCOLOR", (0, 0), (-1, -1), _NAVY),
                    ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                    ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                    ("TOPPADDING", (0, 0), (-1, -1), 5),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
                ]))
                elements.append(p_table)
            else:
                elements.append(Paragraph("Athlete profile metadata not found.", styles["Normal"]))

            # 2. Prescribed Rehab Plan & Per-Exercise Checklist
            elements.append(Paragraph("2. Rehabilitation Plan & Exercise Completion", h2_style))
            if exercise_logs:
                active = exercise_logs[0]
                plan_title = active.get("plan_title") or "Active Rehabilitation Plan"
                plan_notes = active.get("notes") or ""
                source_tag = "Physiotherapist Prescribed" if active.get("prescribed_by_therapist") else "Auto-Generated Phase Plan"
                elements.append(
                    Paragraph(
                        f"<b>Plan:</b> {_safe(plan_title)} ({source_tag})"
                        + (f" &nbsp;|&nbsp; <b>Notes:</b> {_safe(plan_notes)}" if plan_notes else ""),
                        cell_style,
                    )
                )
                elements.append(Spacer(1, 3 * mm))
                ex_rows: list[list[Any]] = [["#", "Exercise Name", "Sets x Reps", "Purpose / Target", "Status"]]
                idx_num = 1
                for log in exercise_logs[:2]:
                    for item in (log.get("exercises") or []):
                        is_done = item.get("completed") if "completed" in item else log.get("completed", False)
                        ex_rows.append([
                            str(idx_num),
                            Paragraph(_safe(item.get("name"), "Exercise"), cell_style),
                            f"{item.get('sets', 3)} x {item.get('reps', 10)}",
                            Paragraph(_safe(item.get("purpose") or item.get("notes"), "Rehab target"), cell_style),
                            "Completed" if is_done else "Pending",
                        ])
                        idx_num += 1
                if len(ex_rows) > 1:
                    ex_table = Table(ex_rows, colWidths=[10 * mm, 52 * mm, 24 * mm, 68 * mm, 26 * mm])
                    ex_table.setStyle(TableStyle([
                        ("BACKGROUND", (0, 0), (-1, 0), _TEAL),
                        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                        ("FONTSIZE", (0, 0), (-1, -1), 8),
                        ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, _SLATE_BG]),
                    ]))
                    elements.append(ex_table)
            else:
                elements.append(Paragraph("No exercise plan logged yet.", cell_style))

            # 3. Sensor Telemetry Summary & Recent Readings
            elements.append(Paragraph("3. Wearable BLE Sensor Telemetry", h2_style))
            if sensor_data:
                gs_vals = [float(r.get("gs", 0.0)) for r in sensor_data]
                sl_vals = [float(r.get("sl", 0.0)) for r in sensor_data]
                pa_vals = [float(r.get("pa", 0.0)) for r in sensor_data]
                sc_vals = [int(r.get("sc", 0)) for r in sensor_data]
                elements.append(
                    Paragraph(
                        f"<b>Summary ({len(sensor_data)} recent packets):</b> "
                        f"Mean Gait Speed: <b>{sum(gs_vals)/len(gs_vals):.2f} m/s</b> (Peak {max(gs_vals):.2f} m/s) &nbsp;|&nbsp; "
                        f"Mean Stride: <b>{sum(sl_vals)/len(sl_vals):.2f} m</b> &nbsp;|&nbsp; "
                        f"Mean Limb Angle: <b>{sum(pa_vals)/len(pa_vals):.1f} deg</b> &nbsp;|&nbsp; "
                        f"Max Steps: <b>{max(sc_vals)}</b>",
                        cell_style,
                    )
                )
                elements.append(Spacer(1, 3 * mm))
                s_rows = [["Timestamp", "Gait Speed (m/s)", "Steps", "Stride (m)", "Angle (deg)", "HR / EMG"]]
                for row in sensor_data[:25]:
                    hr_emg = " / ".join(
                        p for p in [
                            f"{row['hr']} bpm" if row.get("hr") is not None else "",
                            f"{_format_emg(row.get('emg'))} mV" if row.get("emg") is not None else "",
                        ] if p
                    ) or "—"
                    s_rows.append([
                        str(row.get("ts", "")),
                        f"{float(row.get('gs', 0.0)):.2f}",
                        str(row.get("sc", 0)),
                        f"{float(row.get('sl', 0.0)):.2f}",
                        f"{float(row.get('pa', 0.0)):.1f}",
                        hr_emg,
                    ])
                s_table = Table(s_rows, colWidths=[34 * mm, 30 * mm, 22 * mm, 26 * mm, 30 * mm, 38 * mm])
                s_table.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0), _NAVY),
                    ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("FONTSIZE", (0, 0), (-1, -1), 8),
                    ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                    ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, _SLATE_BG]),
                ]))
                elements.append(s_table)
            else:
                elements.append(Paragraph("No BLE sensor telemetry packets uploaded yet.", cell_style))

            # 4. Pain Logs & Clinical Assessments
            elements.append(Paragraph("4. Pain Check-ins & Clinical Assessments", h2_style))
            if pain_logs:
                p_rows: list[list[Any]] = [["Date", "Severity", "Affected Body Regions", "Notes"]]
                for log in pain_logs:
                    p_rows.append([
                        str(log.get("recorded_at", ""))[:16].replace("T", " "),
                        f"{log.get('pain_level', 0)}/10",
                        Paragraph(_safe(log.get("location"), "Knee"), cell_style),
                        Paragraph(_safe(log.get("notes"), "—"), cell_style),
                    ])
                pt = Table(p_rows, colWidths=[34 * mm, 22 * mm, 58 * mm, 66 * mm])
                pt.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0), _TEAL),
                    ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("FONTSIZE", (0, 0), (-1, -1), 8),
                    ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                    ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ]))
                elements.append(pt)
            else:
                elements.append(Paragraph("No pain check-ins recorded yet.", cell_style))

            if assessments:
                elements.append(Spacer(1, 4 * mm))
                a_rows: list[list[Any]] = [["Date", "Instrument", "Score", "Clinical Observations"]]
                for asmt in assessments:
                    a_rows.append([
                        str(asmt.get("assessed_at", ""))[:10],
                        str(asmt.get("assessment_type", "")).upper(),
                        f"{asmt.get('score', '')}",
                        Paragraph(_safe(asmt.get("notes"), "—"), cell_style),
                    ])
                at = Table(a_rows, colWidths=[28 * mm, 36 * mm, 24 * mm, 92 * mm])
                at.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0), _NAVY),
                    ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("FONTSIZE", (0, 0), (-1, -1), 8),
                    ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                ]))
                elements.append(at)

            doc.build(elements)
            return buffer.getvalue()

        return await anyio.to_thread.run_sync(_build_pdf)

    # ── Combined Multi-Patient Caseload / Cohort PDF ─────────

    async def generate_caseload_pdf(self, therapist_id: Optional[str] = None) -> bytes:
        """
        Generate a combined PDF dossier covering ALL patients (for Therapist caseload
        export and Researcher full-cohort PDF download).
        """
        if therapist_id:
            athletes = await self.athlete_repo.find_by_therapist(therapist_id)
        else:
            athletes = await self.athlete_repo.find_all(limit=500)

        # Gather sensor summaries per athlete in one batched SQL query
        sensor_stats_rows = await self.db.fetch_all(
            """
            SELECT
                athlete_id,
                COUNT(*) AS cnt,
                COALESCE(AVG(gs), 0.0) AS avg_gs,
                COALESCE(MAX(gs), 0.0) AS max_gs,
                COALESCE(AVG(sl), 0.0) AS avg_sl,
                COALESCE(AVG(pa), 0.0) AS avg_pa,
                COALESCE(MAX(sc), 0) AS max_sc
            FROM sensor_data
            GROUP BY athlete_id
            """
        )
        sensor_by_ath = {str(r["athlete_id"]): r for r in sensor_stats_rows}

        def _build_caseload() -> bytes:
            buffer = io.BytesIO()
            doc = SimpleDocTemplate(
                buffer,
                pagesize=A4,
                leftMargin=13 * mm,
                rightMargin=13 * mm,
                topMargin=14 * mm,
                bottomMargin=14 * mm,
            )
            styles = getSampleStyleSheet()
            title_style = ParagraphStyle(
                "CohortTitle",
                parent=styles["Title"],
                textColor=_NAVY,
                fontSize=17,
                alignment=0,
                spaceAfter=4,
            )
            h2_style = ParagraphStyle(
                "CohortH2",
                parent=styles["Heading2"],
                textColor=_NAVY,
                fontSize=12,
                spaceBefore=10,
                spaceAfter=6,
            )
            cell_style = ParagraphStyle(
                "CohortCell",
                parent=styles["Normal"],
                fontSize=7.8,
                leading=10,
                textColor=_NAVY,
            )

            elements: list[Any] = []
            gen_ts = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
            total = len(athletes)
            avg_prog = round(sum(int(a.get("progress_percent") or 0) for a in athletes) / total, 1) if total else 0.0
            avg_adh = round(sum(int(a.get("adherence_percent") or 0) for a in athletes) / total, 1) if total else 0.0
            near_cnt = sum(1 for a in athletes if a.get("status") == "near_recovery")
            attn_cnt = sum(1 for a in athletes if a.get("status") == "needs_attention")

            elements.append(Paragraph("Psycopia ACL Rehabilitation — Combined Patients Report", title_style))
            elements.append(
                Paragraph(
                    f"Generated: {gen_ts} &nbsp;|&nbsp; Total Patients: <b>{total}</b> &nbsp;|&nbsp; "
                    f"Mean Recovery: <b>{avg_prog}%</b> &nbsp;|&nbsp; Mean Adherence: <b>{avg_adh}%</b> &nbsp;|&nbsp; "
                    f"Near Recovery: <b>{near_cnt}</b> &nbsp;|&nbsp; Needs Attention: <b>{attn_cnt}</b>",
                    cell_style,
                )
            )
            elements.append(Spacer(1, 5 * mm))

            elements.append(Paragraph("1. Master Patient Roster & Sensor Comparison", h2_style))
            if not athletes:
                elements.append(Paragraph("No enrolled athlete records available yet.", cell_style))
                doc.build(elements)
                return buffer.getvalue()

            roster_rows: list[list[Any]] = [[
                "Patient (Age)",
                "Condition / Arm",
                "Wk",
                "Recovered / Left",
                "Adherence",
                "Pain / Area",
                "Gait / Angle / Steps",
            ]]

            for ath in athletes:
                aid = str(ath["_id"])
                st = sensor_by_ath.get(aid, {})
                age_str = f" ({ath['age']}y)" if ath.get("age") else ""
                arm_str = ath.get("study_group") or "unassigned"
                pain_str = (
                    f"{ath['pain_severity']}/10"
                    if ath.get("pain_severity") is not None
                    else "0/10"
                )
                loc_str = ath.get("pain_locations") or "—"
                gait_summary = (
                    f"{float(st.get('avg_gs', 0.0)):.2f} m/s | "
                    f"{float(st.get('avg_pa', 0.0)):.1f} deg | "
                    f"{int(st.get('max_sc', 0))} stp"
                    if st
                    else "No BLE data"
                )
                roster_rows.append([
                    Paragraph(f"<b>{_safe(ath.get('full_name'), 'Athlete')}</b>{escape(age_str)}", cell_style),
                    Paragraph(f"{_safe(ath.get('sport'), 'ACL')}<br/><i>({escape(arm_str)})</i>", cell_style),
                    str(ath.get("recovery_week", 1)),
                    f"{ath.get('progress_percent', 0)}% / {ath.get('remaining_percent', 100)}%",
                    f"{ath.get('adherence_percent', 0)}% ({ath.get('completed_exercises', 0)}/{ath.get('total_exercises', 0)})",
                    Paragraph(f"<b>{escape(pain_str)}</b><br/>{_safe(loc_str)}", cell_style),
                    Paragraph(escape(gait_summary), cell_style),
                ])

            rt = Table(
                roster_rows,
                colWidths=[33 * mm, 31 * mm, 10 * mm, 24 * mm, 24 * mm, 30 * mm, 32 * mm],
            )
            rt.setStyle(TableStyle([
                ("BACKGROUND", (0, 0), (-1, 0), _NAVY),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 7.5),
                ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, _SLATE_BG]),
            ]))
            elements.append(rt)

            # 2. Individual Patient Plan & Diet Breakdown
            elements.append(Spacer(1, 6 * mm))
            elements.append(Paragraph("2. Individual Patient Rehab Plans, Exercises & Diet Notes", h2_style))
            for idx, ath in enumerate(athletes, start=1):
                aid = str(ath["_id"])
                st = sensor_by_ath.get(aid, {})
                active_ex = ath.get("active_exercises") or []
                done_names = [
                    str(e.get("name", "Exercise"))
                    for e in active_ex
                    if isinstance(e, dict) and e.get("completed") is True
                ]
                pending_names = [
                    str(e.get("name", "Exercise"))
                    for e in active_ex
                    if isinstance(e, dict) and not e.get("completed")
                ]
                card_rows = [
                    [
                        Paragraph(
                            f"<b>{idx}. {_safe(ath.get('full_name'), 'Athlete')}</b> ({_safe(ath.get('email'))})",
                            cell_style,
                        ),
                        Paragraph(
                            f"<b>Recovered:</b> {ath.get('progress_percent', 0)}% &nbsp;|&nbsp; "
                            f"<b>Remaining:</b> {ath.get('remaining_percent', 100)}% &nbsp;|&nbsp; "
                            f"<b>Status:</b> {_safe(ath.get('status'))}",
                            cell_style,
                        ),
                    ],
                    [
                        Paragraph(
                            f"<b>Plan:</b> {_safe(ath.get('active_plan_title') or ath.get('protocol'), 'Standard Plan')}<br/>"
                            f"<b>Diet / Care:</b> {_safe(ath.get('diet_plan'), 'Standard recovery nutrition')}",
                            cell_style,
                        ),
                        Paragraph(
                            f"<b>Sensor Packets:</b> {int(st.get('cnt', 0))} &nbsp;|&nbsp; "
                            f"<b>Peak Gait:</b> {float(st.get('max_gs', 0.0)):.2f} m/s &nbsp;|&nbsp; "
                            f"<b>Mean Stride:</b> {float(st.get('avg_sl', 0.0)):.2f} m",
                            cell_style,
                        ),
                    ],
                    [
                        Paragraph(
                            f"<b>Completed Exercises ({len(done_names)}):</b> {_safe(', '.join(done_names), 'None marked yet')}",
                            cell_style,
                        ),
                        Paragraph(
                            f"<b>Remaining Exercises ({len(pending_names)}):</b> {_safe(', '.join(pending_names), 'All complete / none')}",
                            cell_style,
                        ),
                    ],
                ]
                ct = Table(card_rows, colWidths=[92 * mm, 92 * mm])
                ct.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#E8F6F3")),
                    ("GRID", (0, 0), (-1, -1), 0.5, _BORDER),
                    ("VALIGN", (0, 0), (-1, -1), "TOP"),
                    ("TOPPADDING", (0, 0), (-1, -1), 4),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                ]))
                elements.append(ct)
                elements.append(Spacer(1, 3 * mm))
                if idx % 6 == 0 and idx < total:
                    elements.append(PageBreak())

            doc.build(elements)
            return buffer.getvalue()

        return await anyio.to_thread.run_sync(_build_caseload)
