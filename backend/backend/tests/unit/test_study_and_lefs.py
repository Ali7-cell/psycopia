"""
tests/unit/test_study_and_lefs.py — Tests for study groups, LEFS assessments, dynamic instruments, export CSV, and researcher module.
"""

from __future__ import annotations

import time
import pytest
from httpx import AsyncClient

from app.models.assessment import AssessmentCreate, AssessmentType
from app.models.sensor import SensorPacket
from app.services.exercise_service import generate_exercise_plan


class TestSensorHREMGValidation:
    """Test HR and sEMG field validation on SensorPacket."""

    def test_valid_packet_with_hr_and_emg(self):
        packet = SensorPacket(
            gs=1.2,
            sc=45,
            sl=0.8,
            pa=12.5,
            ts=int(time.time()) - 10,
            hr=75,
            emg=[0.24, 0.45, 0.12],
        )
        assert packet.hr == 75
        assert packet.emg == [0.24, 0.45, 0.12]

    def test_valid_packet_without_hr_and_emg(self):
        """Backward compatibility: IMU-only packets must validate fine."""
        packet = SensorPacket(
            gs=1.2,
            sc=45,
            sl=0.8,
            pa=12.5,
            ts=int(time.time()) - 10,
        )
        assert packet.hr is None
        assert packet.emg is None

    def test_invalid_hr_too_high(self):
        with pytest.raises(ValueError, match="Heart rate must be between 30 and 220 bpm"):
            SensorPacket(
                gs=1.2,
                sc=45,
                sl=0.8,
                pa=12.5,
                ts=int(time.time()) - 10,
                hr=250,
            )

    def test_invalid_hr_too_low(self):
        with pytest.raises(ValueError, match="Heart rate must be between 30 and 220 bpm"):
            SensorPacket(
                gs=1.2,
                sc=45,
                sl=0.8,
                pa=12.5,
                ts=int(time.time()) - 10,
                hr=15,
            )

    def test_invalid_emg_negative_value(self):
        with pytest.raises(ValueError, match="EMG values must be non-negative"):
            SensorPacket(
                gs=1.2,
                sc=45,
                sl=0.8,
                pa=12.5,
                ts=int(time.time()) - 10,
                emg=[0.5, -0.1],
            )


class TestLEFSValidation:
    """Test LEFS assessment model validation."""

    def test_valid_lefs(self):
        assessment = AssessmentCreate(
            athlete_id="ath-123",
            assessment_type=AssessmentType.LEFS,
            score=68.0,
            item_scores=[3, 4, 3, 4, 3, 3, 4, 4, 3, 3, 4, 3, 3, 4, 3, 4, 3, 4, 4, 4],
        )
        assert assessment.score == 68.0
        assert len(assessment.item_scores) == 20

    def test_invalid_negative_score(self):
        with pytest.raises(ValueError, match="Score cannot be negative"):
            AssessmentCreate(
                athlete_id="ath-123",
                assessment_type=AssessmentType.LEFS,
                score=-5.0,
            )

    def test_invalid_item_score_negative(self):
        with pytest.raises(ValueError, match="Item scores cannot be negative"):
            AssessmentCreate(
                athlete_id="ath-123",
                assessment_type=AssessmentType.LEFS,
                score=50.0,
                item_scores=[-1, 2, 3],
            )


@pytest.mark.asyncio
class TestResearchEndpointsAndStudyGroup:
    """Integration tests for dynamic instruments, study group, export CSV, and researcher module."""

    async def _register_and_login(
        self, client: AsyncClient, email: str, role: str
    ) -> dict:
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": "StrongPass1!",
                "full_name": f"Test {role.title()}",
                "role": role,
            },
        )
        login_res = await client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": "StrongPass1!"},
        )
        data = login_res.json()
        data["user"] = reg_res.json()
        return data

    async def test_get_instrument_types(self, client: AsyncClient):
        """Any authenticated user can fetch instrument types."""
        auth_data = await self._register_and_login(
            client, "inst_test@test.com", "therapist"
        )
        response = await client.get(
            "/api/v1/assessments/instrument-types",
            headers={"Authorization": f"Bearer {auth_data['access_token']}"},
        )
        assert response.status_code == 200
        instruments = response.json()
        assert len(instruments) == 6
        ids = [i["id"] for i in instruments]
        assert "inst-lefs" in ids
        assert "inst-ikdc" in ids
        assert "inst-y-balance" in ids
        assert "inst-mmt" in ids
        assert "inst-lysholm" in ids
        assert "inst-single-leg-hop" in ids

    async def test_therapist_can_update_study_group(self, client: AsyncClient):
        therapist_auth = await self._register_and_login(
            client, "therapist_group@test.com", "therapist"
        )
        athlete_auth = await self._register_and_login(
            client, "athlete_group@test.com", "athlete"
        )
        user_id = athlete_auth["user"].get("_id") or athlete_auth["user"].get("id")
        # Create athlete profile
        ath_res = await client.post(
            "/api/v1/athletes/",
            json={
                "user_id": user_id,
                "age": 25,
                "gender": "female",
                "sport": "Soccer",
                "recovery_week": 4,
            },
            headers={"Authorization": f"Bearer {athlete_auth['access_token']}"},
        )
        athlete_id = ath_res.json().get("_id") or ath_res.json().get("id")

        # Assign study group
        update_res = await client.put(
            f"/api/v1/athletes/{athlete_id}/study-group",
            json={"study_group": "intervention"},
            headers={"Authorization": f"Bearer {therapist_auth['access_token']}"},
        )
        assert update_res.status_code == 200
        assert update_res.json()["study_group"] == "intervention"

    async def test_export_study_csv_endpoint(self, client: AsyncClient):
        researcher_auth = await self._register_and_login(
            client, "researcher_export@test.com", "researcher"
        )
        response = await client.get(
            "/api/v1/reports/export/csv",
            headers={"Authorization": f"Bearer {researcher_auth['access_token']}"},
        )
        assert response.status_code == 200
        assert response.headers["content-type"].startswith("text/csv")
        assert "study_group" in response.text

    async def test_researcher_dashboard_endpoint(self, client: AsyncClient):
        researcher_auth = await self._register_and_login(
            client, "researcher_dash@test.com", "researcher"
        )
        response = await client.get(
            "/api/v1/researcher/dashboard",
            headers={"Authorization": f"Bearer {researcher_auth['access_token']}"},
        )
        assert response.status_code == 200
        data = response.json()
        assert "total_enrolled" in data
        assert "intervention_count" in data
        assert "control_count" in data
        assert "group_comparisons" in data
        assert "intervention" in data["group_comparisons"]
        assert "control" in data["group_comparisons"]

    async def test_researcher_profile_update(self, client: AsyncClient):
        researcher_auth = await self._register_and_login(
            client, "researcher_prof@test.com", "researcher"
        )
        response = await client.put(
            "/api/v1/researcher/me",
            json={"full_name": "Dr. Kinza (Lead Researcher)"},
            headers={"Authorization": f"Bearer {researcher_auth['access_token']}"},
        )
        assert response.status_code == 200
        assert response.json()["full_name"] == "Dr. Kinza (Lead Researcher)"
