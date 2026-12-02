"""
tests/unit/test_auth.py — Auth flow + brute-force lockout tests.
"""

from __future__ import annotations

import pytest
from httpx import AsyncClient

from app.core.security import (
    _login_attempts,
    _lockouts,
    reset_login_attempts,
)


@pytest.mark.asyncio
class TestRegistration:
    async def test_register_success(self, client: AsyncClient):
        response = await client.post(
            "/api/v1/auth/register",
            json={
                "email": "new@example.com",
                "password": "StrongPass1!",
                "full_name": "New User",
                "role": "athlete",
            },
        )
        assert response.status_code == 201
        data = response.json()
        assert data["email"] == "new@example.com"
        assert data["role"] == "athlete"
        assert "password_hash" not in data  # Must not leak

    async def test_register_duplicate_email(
        self, client: AsyncClient, registered_user
    ):
        response = await client.post(
            "/api/v1/auth/register",
            json={
                "email": "test@example.com",  # Already registered
                "password": "StrongPass1!",
                "full_name": "Duplicate",
                "role": "athlete",
            },
        )
        assert response.status_code == 409

    async def test_register_weak_password(self, client: AsyncClient):
        response = await client.post(
            "/api/v1/auth/register",
            json={
                "email": "weak@example.com",
                "password": "short",
                "full_name": "Weak Pass",
                "role": "athlete",
            },
        )
        assert response.status_code == 422  # Pydantic validation


@pytest.mark.asyncio
class TestLogin:
    async def test_login_success(
        self, client: AsyncClient, registered_user
    ):
        response = await client.post(
            "/api/v1/auth/login",
            json={
                "email": "test@example.com",
                "password": "TestPass123!",
            },
        )
        assert response.status_code == 200
        data = response.json()
        assert "access_token" in data
        assert "refresh_token" in data
        assert data["token_type"] == "bearer"

    async def test_login_wrong_password(
        self, client: AsyncClient, registered_user
    ):
        reset_login_attempts("test@example.com")
        response = await client.post(
            "/api/v1/auth/login",
            json={
                "email": "test@example.com",
                "password": "WrongPassword1!",
            },
        )
        assert response.status_code == 401
        # Must NOT say "wrong password" — same message as unknown email
        assert "Invalid email or password" in response.json()["detail"]

    async def test_login_unknown_email(self, client: AsyncClient):
        reset_login_attempts("unknown@example.com")
        response = await client.post(
            "/api/v1/auth/login",
            json={
                "email": "unknown@example.com",
                "password": "SomePass1!",
            },
        )
        assert response.status_code == 401
        # Same message — never leaks whether the email exists
        assert "Invalid email or password" in response.json()["detail"]


@pytest.mark.asyncio
class TestBruteForceProtection:
    async def test_lockout_after_max_attempts(
        self, client: AsyncClient, registered_user
    ):
        email = "test@example.com"
        reset_login_attempts(email)

        # 5 failed attempts
        for _ in range(5):
            await client.post(
                "/api/v1/auth/login",
                json={"email": email, "password": "Wrong1!Wrong"},
            )

        # 6th attempt should be 429
        response = await client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": "Wrong1!Wrong"},
        )
        assert response.status_code == 429
        assert "Too many" in response.json()["detail"]

        # Clean up
        reset_login_attempts(email)

    async def test_same_error_for_locked_vs_wrong_password(
        self, client: AsyncClient, registered_user
    ):
        """Lockout message should NOT reveal whether the email exists."""
        email = "test@example.com"
        reset_login_attempts(email)

        # Trigger lockout
        for _ in range(5):
            await client.post(
                "/api/v1/auth/login",
                json={"email": email, "password": "Wrong1!Wrong"},
            )

        response = await client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": "TestPass123!"},
        )
        # Even the correct password should get 429 during lockout
        assert response.status_code == 429

        reset_login_attempts(email)


@pytest.mark.asyncio
class TestLogout:
    async def test_logout(
        self, client: AsyncClient, auth_tokens
    ):
        response = await client.post(
            "/api/v1/auth/logout",
            json={"refresh_token": auth_tokens["refresh_token"]},
            headers={"Authorization": f"Bearer {auth_tokens['access_token']}"},
        )
        assert response.status_code == 204
