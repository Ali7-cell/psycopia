"""
tests/unit/test_token_rotation.py — Refresh token rotation + reuse detection.

Tests the three-branch refresh flow:
1. Garbage token → plain 401
2. Valid, unused → rotate + issue new pair
3. Valid, already used → theft signal → full revocation
"""

from __future__ import annotations

import pytest
from httpx import AsyncClient

from app.core.security import hash_refresh_token, reset_login_attempts


@pytest.mark.asyncio
class TestSHA256Determinism:
    async def test_same_input_same_hash(self):
        """SHA-256 must produce the same hash for the same token (bcrypt would fail this)."""
        token = "test-refresh-token-12345"
        hash1 = hash_refresh_token(token)
        hash2 = hash_refresh_token(token)
        assert hash1 == hash2, "SHA-256 hash must be deterministic"

    async def test_different_input_different_hash(self):
        hash1 = hash_refresh_token("token-a")
        hash2 = hash_refresh_token("token-b")
        assert hash1 != hash2


@pytest.mark.asyncio
class TestRefreshRotation:
    async def test_refresh_issues_new_pair(
        self, client: AsyncClient, auth_tokens
    ):
        """Case 2: valid, unused token → rotation → new pair."""
        response = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": auth_tokens["refresh_token"]},
        )
        assert response.status_code == 200
        data = response.json()
        assert "access_token" in data
        assert "refresh_token" in data
        # New tokens should be different from old ones
        assert data["refresh_token"] != auth_tokens["refresh_token"]

    async def test_old_token_fails_after_rotation(
        self, client: AsyncClient, auth_tokens
    ):
        """After rotation, the old token should be marked as used."""
        # First refresh — rotates the token
        response1 = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": auth_tokens["refresh_token"]},
        )
        assert response1.status_code == 200

        # Second use of the SAME old token — should detect as theft
        response2 = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": auth_tokens["refresh_token"]},
        )
        assert response2.status_code == 401
        assert "compromised" in response2.json()["detail"].lower() or \
               "re-login" in response2.json()["detail"].lower()


@pytest.mark.asyncio
class TestReuseDetection:
    async def test_garbage_token_plain_401(self, client: AsyncClient):
        """Case 1: completely random/invalid token → plain 401, NO revocation."""
        response = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": "completely-garbage-token-xyz"},
        )
        assert response.status_code == 401

    async def test_reused_token_revokes_all(
        self, client: AsyncClient, registered_user, db
    ):
        """
        Case 3: replay of already-rotated token = theft.
        Must revoke ALL tokens for the user.
        """
        reset_login_attempts("test@example.com")

        # Login to get initial tokens
        login_resp = await client.post(
            "/api/v1/auth/login",
            json={"email": "test@example.com", "password": "TestPass123!"},
        )
        tokens = login_resp.json()
        original_refresh = tokens["refresh_token"]

        # Rotate once — old token becomes is_used=True
        rotate_resp = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": original_refresh},
        )
        assert rotate_resp.status_code == 200
        new_tokens = rotate_resp.json()

        # Replay the ORIGINAL (now used) token — theft signal
        theft_resp = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": original_refresh},
        )
        assert theft_resp.status_code == 401

        # The NEW token should ALSO be revoked (all tokens for user)
        after_revoke = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": new_tokens["refresh_token"]},
        )
        # Should fail because all tokens were revoked
        assert after_revoke.status_code == 401
