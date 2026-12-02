"""
tests/unit/test_invites.py — Tests for therapist invites, validation, and auto-linking on register.
"""

from __future__ import annotations

import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
class TestInvitesAndRoleGuards:
    async def test_therapist_create_invite_and_athlete_register_link(self, client: AsyncClient):
        # 1. Register and login therapist
        t_reg = await client.post(
            "/api/v1/auth/register",
            json={
                "email": "dr.smith@example.com",
                "password": "StrongPassword123!",
                "full_name": "Dr. Smith",
                "role": "therapist",
            },
        )
        assert t_reg.status_code == 201

        t_login = await client.post(
            "/api/v1/auth/login",
            json={
                "email": "dr.smith@example.com",
                "password": "StrongPassword123!",
            },
        )
        assert t_login.status_code == 200
        t_token = t_login.json()["access_token"]
        t_headers = {"Authorization": f"Bearer {t_token}"}

        # 2. Therapist creates invite for new athlete
        invite_res = await client.post(
            "/api/v1/therapist/invites",
            headers=t_headers,
            json={"email": "invited.athlete@example.com"},
        )
        assert invite_res.status_code == 201
        invite_data = invite_res.json()
        assert invite_data["email"] == "invited.athlete@example.com"
        assert invite_data["status"] == "pending"
        token = invite_data["token"]
        assert len(token) > 20

        # 3. Public endpoint to validate invite token
        val_res = await client.get(f"/api/v1/auth/invite/{token}")
        assert val_res.status_code == 200
        val_data = val_res.json()
        assert val_data["email"] == "invited.athlete@example.com"
        assert val_data["status"] == "pending"

        # 4. Athlete registers using the invite token
        ath_reg = await client.post(
            "/api/v1/auth/register",
            json={
                "email": "invited.athlete@example.com",
                "password": "AthletePass123!",
                "full_name": "Invited Athlete",
                "role": "athlete",
                "invite_token": token,
            },
        )
        assert ath_reg.status_code == 201
        ath_data = ath_reg.json()
        assert ath_data["email"] == "invited.athlete@example.com"

        # 5. Therapist fetches patients — newly registered athlete must be listed
        patients_res = await client.get("/api/v1/therapist/patients", headers=t_headers)
        assert patients_res.status_code == 200
        patients_data = patients_res.json()["data"]
        ath_user_id = ath_data.get("_id") or ath_data.get("id")
        matching = [p for p in patients_data if p.get("user_id") == ath_user_id]
        assert len(matching) == 1

        # 6. Athlete logs in and tries to access therapist / researcher endpoints -> 403
        ath_login = await client.post(
            "/api/v1/auth/login",
            json={
                "email": "invited.athlete@example.com",
                "password": "AthletePass123!",
            },
        )
        ath_token = ath_login.json()["access_token"]
        ath_headers = {"Authorization": f"Bearer {ath_token}"}

        blocked_therapist = await client.get("/api/v1/therapist/patients", headers=ath_headers)
        assert blocked_therapist.status_code == 403

        blocked_researcher = await client.get("/api/v1/researcher/dashboard", headers=ath_headers)
        assert blocked_researcher.status_code == 403

    async def test_invalid_invite_token_returns_404(self, client: AsyncClient):
        res = await client.get("/api/v1/auth/invite/non_existent_token_12345")
        assert res.status_code == 404
