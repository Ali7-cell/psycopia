"""
tests/unit/test_role_guards.py — Role-based access control tests.

Verifies that:
- Athletes cannot access therapist endpoints
- Therapists cannot access athlete-only endpoints (if any)
- Researchers have appropriate access
"""

from __future__ import annotations

import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
class TestRoleGuards:
    async def _register_and_login(
        self, client: AsyncClient, email: str, role: str
    ) -> dict:
        """Helper: register a user with a specific role and return tokens."""
        await client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": "StrongPass1!",
                "full_name": f"Test {role.title()}",
                "role": role,
            },
        )
        response = await client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": "StrongPass1!"},
        )
        return response.json()

    async def test_athlete_cannot_access_therapist_patients(
        self, client: AsyncClient
    ):
        """Athletes must be rejected from /therapist/patients."""
        tokens = await self._register_and_login(
            client, "athlete_guard@test.com", "athlete"
        )
        response = await client.get(
            "/api/v1/therapist/patients",
            headers={"Authorization": f"Bearer {tokens['access_token']}"},
        )
        assert response.status_code == 403

    async def test_athlete_cannot_create_assessment(
        self, client: AsyncClient
    ):
        """Athletes must be rejected from creating assessments (therapist-only)."""
        tokens = await self._register_and_login(
            client, "athlete_assess@test.com", "athlete"
        )
        response = await client.post(
            "/api/v1/assessments/",
            json={
                "athlete_id": "some_id",
                "assessment_type": "ikdc",
                "score": 85.0,
            },
            headers={"Authorization": f"Bearer {tokens['access_token']}"},
        )
        assert response.status_code == 403

    async def test_athlete_cannot_create_protocol(
        self, client: AsyncClient
    ):
        """Athletes must be rejected from creating protocols."""
        tokens = await self._register_and_login(
            client, "athlete_proto@test.com", "athlete"
        )
        response = await client.post(
            "/api/v1/protocols/",
            json={
                "athlete_id": "some_id",
                "title": "Test Protocol",
                "phase": "phase_1",
                "frequency_per_week": 3,
                "duration_weeks": 4,
            },
            headers={"Authorization": f"Bearer {tokens['access_token']}"},
        )
        assert response.status_code == 403

    async def test_therapist_can_access_patients(
        self, client: AsyncClient
    ):
        """Therapists should be allowed to access their patient list."""
        tokens = await self._register_and_login(
            client, "therapist_guard@test.com", "therapist"
        )
        response = await client.get(
            "/api/v1/therapist/patients",
            headers={"Authorization": f"Bearer {tokens['access_token']}"},
        )
        # 200 = access granted (may return empty list)
        assert response.status_code == 200

    async def test_unauthenticated_request_rejected(
        self, client: AsyncClient
    ):
        """Requests without a token should get 401."""
        response = await client.get("/api/v1/athletes/me")
        assert response.status_code in (401, 403)
