"""
tests/unit/test_production_workflows.py — End-to-end integration tests for:
1. Athlete registration & profile/pain persistence (full_name, phone, age, sport, pain_severity, pain_locations)
2. Therapist roster visibility for self-registered athletes + zero dummy data defaults
3. Therapist exercise & diet plan prescription -> Athlete RehabPlan sync & pop-up acknowledgment
4. Per-exercise item completion toggle & mathematical adherence/recovery consistency
5. Single-patient PDF, combined all-patients Caseload PDF, and float-EMG Sensor/Study CSV exports
"""

from __future__ import annotations

import time
import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
class TestProductionWorkflows:
    async def test_full_athlete_therapist_researcher_lifecycle(self, client: AsyncClient):
        # 1. Self-register Athlete ("Ali") with sport, age, pain_severity & pain_locations
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={
                "email": "ali.athlete@example.com",
                "password": "StrongPassword123!",
                "full_name": "Ali",
                "role": "athlete",
                "phone": "+92 300 1234567",
                "sport": "Track & Field",
                "age": 23,
                "pain_severity": 6,
                "pain_locations": "Knee (Patellar), Quadriceps",
            },
        )
        assert reg_res.status_code == 201
        assert reg_res.json()["full_name"] == "Ali"

        ath_login = await client.post(
            "/api/v1/auth/login",
            json={"email": "ali.athlete@example.com", "password": "StrongPassword123!"},
        )
        assert ath_login.status_code == 200
        ath_headers = {"Authorization": f"Bearer {ath_login.json()['access_token']}"}

        # Verify GET /api/v1/athletes/me returns saved full_name, phone, age, sport, pain
        me_res = await client.get("/api/v1/athletes/me", headers=ath_headers)
        assert me_res.status_code == 200
        me = me_res.json()
        athlete_id = me.get("id") or me.get("_id")
        assert me["full_name"] == "Ali"
        assert me["phone"] == "+92 300 1234567"
        assert me["age"] == 23
        assert me["sport"] == "Track & Field"
        assert me["pain_severity"] == 6
        assert "Knee (Patellar)" in me["pain_locations"]
        assert me["adherence_percent"] == 0

        # Update Athlete profile (name, age, week, pain severity) via PUT /api/v1/athletes/{id}
        upd_res = await client.put(
            f"/api/v1/athletes/{athlete_id}",
            headers=ath_headers,
            json={
                "full_name": "Ali Liaqat",
                "phone": "+92 301 9998887",
                "age": 24,
                "recovery_week": 4,
                "pain_severity": 4,
                "pain_locations": "Knee (Medial)",
            },
        )
        assert upd_res.status_code == 200
        upd = upd_res.json()
        assert upd["full_name"] == "Ali Liaqat"
        assert upd["age"] == 24
        assert upd["recovery_week"] == 4
        assert upd["pain_severity"] == 4
        assert upd["pain_locations"] == "Knee (Medial)"

        # Upload BLE sensor packet (including float EMG via DB)
        sensor_res = await client.post(
            "/api/v1/sensors/upload",
            headers=ath_headers,
            json={
                "packets": [
                    {
                        "gs": 1.28,
                        "sc": 120,
                        "sl": 0.74,
                        "pa": 14.5,
                        "ts": int(time.time()) - 5,
                        "hr": 88,
                    }
                ]
            },
        )
        assert sensor_res.status_code in (200, 201)

        # 2. Register & login Physiotherapist — must see self-registered Ali immediately!
        await client.post(
            "/api/v1/auth/register",
            json={
                "email": "physio@example.com",
                "password": "StrongPassword123!",
                "full_name": "Dr. Physio",
                "role": "therapist",
            },
        )
        t_login = await client.post(
            "/api/v1/auth/login",
            json={"email": "physio@example.com", "password": "StrongPassword123!"},
        )
        t_headers = {"Authorization": f"Bearer {t_login.json()['access_token']}"}

        roster_res = await client.get("/api/v1/therapist/patients", headers=t_headers)
        assert roster_res.status_code == 200
        roster = roster_res.json()["data"]
        ali_row = next((p for p in roster if (p.get("id") or p.get("_id")) == athlete_id), None)
        assert ali_row is not None
        assert ali_row["full_name"] == "Ali Liaqat"
        assert ali_row["adherence_percent"] == 0

        # 3. Therapist prescribes custom 2-exercise plan + diet plan to Ali
        presc_res = await client.post(
            f"/api/v1/therapist/patients/{athlete_id}/prescribe",
            headers=t_headers,
            json={
                "plan_title": "Custom Quad & Stability Protocol",
                "diet_plan": "High protein (1.6g/kg), Vitamin C + Collagen, 3L water",
                "clinical_notes": "Keep flexion controlled under 60 degrees.",
                "study_group": "intervention",
                "replace_existing_exercises": True,
                "exercises": [
                    {
                        "name": "Terminal Knee Extension (Band)",
                        "sets": 3,
                        "reps": 15,
                        "duration_minutes": 10,
                        "purpose": "VMO lock",
                        "instructions": "Slow 2-sec hold at full extension.",
                    },
                    {
                        "name": "Single-Leg Mini Squat",
                        "sets": 3,
                        "reps": 10,
                        "duration_minutes": 12,
                        "purpose": "Eccentric quad control",
                        "instructions": "Keep knee tracking over 2nd toe.",
                    },
                ],
            },
        )
        assert presc_res.status_code == 200

        # 4. Athlete fetches exercises -> sees prescribed plan with unacknowledged pop-up flag
        ex_res = await client.get(f"/api/v1/exercises/athlete/{athlete_id}", headers=ath_headers)
        assert ex_res.status_code == 200
        logs = ex_res.json()["data"]
        assert len(logs) == 1
        plan_log = logs[0]
        log_id = plan_log.get("id") or plan_log.get("_id")
        assert plan_log["prescribed_by_therapist"] is True
        assert plan_log["acknowledged_by_athlete"] is False
        assert plan_log["plan_title"] == "Custom Quad & Stability Protocol"
        assert len(plan_log["exercises"]) == 2

        # Acknowledge pop-up
        ack_res = await client.put(f"/api/v1/exercises/{log_id}/acknowledge", headers=ath_headers)
        assert ack_res.status_code == 200
        assert ack_res.json()["acknowledged_by_athlete"] is True

        # Mark item 0 completed -> adherence must become 50% (1 of 2), overall completed=False
        t1 = await client.put(
            f"/api/v1/exercises/{log_id}/items/0",
            headers=ath_headers,
            json={"completed": True},
        )
        assert t1.status_code == 200
        assert t1.json()["completed"] is False
        assert t1.json()["exercises"][0]["completed"] is True
        assert t1.json()["exercises"][1]["completed"] is False

        # Verify Therapist sees 50% adherence and updated recovery % / remaining %
        roster_after = await client.get("/api/v1/therapist/patients", headers=t_headers)
        ali_after = next(
            p for p in roster_after.json()["data"] if (p.get("id") or p.get("_id")) == athlete_id
        )
        assert ali_after["adherence_percent"] == 50
        assert ali_after["completed_exercises"] == 1
        assert ali_after["total_exercises"] == 2
        assert ali_after["progress_percent"] + ali_after["remaining_percent"] == 100

        # Mark item 1 completed -> 100% adherence and log.completed == True
        t2 = await client.put(
            f"/api/v1/exercises/{log_id}/items/1",
            headers=ath_headers,
            json={"completed": True},
        )
        assert t2.status_code == 200
        assert t2.json()["completed"] is True

        # 5. Verify Single-Patient PDF, Combined Caseload PDF, Sensor CSV, and Study CSV
        pdf_single = await client.get(f"/api/v1/reports/pdf/{athlete_id}", headers=ath_headers)
        assert pdf_single.status_code == 200
        assert pdf_single.content[:4] == b"%PDF"

        pdf_caseload = await client.get("/api/v1/reports/caseload-pdf", headers=t_headers)
        assert pdf_caseload.status_code == 200
        assert pdf_caseload.content[:4] == b"%PDF"

        csv_sensor = await client.get(f"/api/v1/reports/sensor-csv/{athlete_id}", headers=t_headers)
        assert csv_sensor.status_code == 200
        assert "gait_speed_ms" in csv_sensor.text
        assert "1.28" in csv_sensor.text

        csv_study = await client.get("/api/v1/reports/export/csv", headers=t_headers)
        assert csv_study.status_code == 200
        assert "Ali Liaqat" in csv_study.text
        assert "Track & Field" in csv_study.text
