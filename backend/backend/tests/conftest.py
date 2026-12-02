"""
tests/conftest.py — Shared test fixtures for async tests against Neon Postgres test branch.
"""

from __future__ import annotations

import os
from pathlib import Path

import pytest_asyncio
from dotenv import dotenv_values
from httpx import ASGITransport, AsyncClient
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

# Load .env so TEST_DATABASE_URL is available without hardcoding credentials
_env_path = Path(__file__).resolve().parent.parent / ".env"
_env_vals = dotenv_values(_env_path) if _env_path.exists() else {}
_test_db_url = os.environ.get("TEST_DATABASE_URL") or _env_vals.get("TEST_DATABASE_URL") or _env_vals.get("DATABASE_URL") or ""

os.environ["DATABASE_URL"] = _test_db_url
os.environ["JWT_SECRET_KEY"] = "test-secret-key-do-not-use-in-production"
os.environ["JWT_ALGORITHM"] = "HS256"
os.environ["ACCESS_TOKEN_EXPIRE_MINUTES"] = "30"
os.environ["REFRESH_TOKEN_EXPIRE_DAYS"] = "30"
os.environ["ENVIRONMENT"] = "testing"

from app.main import app  # noqa: E402
import app.db.postgres as pg_module  # noqa: E402
from app.core.security import _login_attempts, _lockouts  # noqa: E402

_TRUNCATE_SQL = """
TRUNCATE TABLE
    protocol_audit_log,
    protocols,
    assessments,
    pain_logs,
    exercise_logs,
    sensor_data,
    invites,
    athletes,
    refresh_tokens,
    users
RESTART IDENTITY CASCADE;
"""


@pytest_asyncio.fixture(scope="session")
async def test_pool():
    """Session-scoped psycopg3 ConnectionPool to the Neon test branch."""
    pool = ConnectionPool(
        conninfo=_test_db_url,
        min_size=1,
        max_size=4,
        open=True,
        kwargs={"row_factory": dict_row, "autocommit": True},
    )
    yield pool
    pool.close()


@pytest_asyncio.fixture(autouse=True)
async def setup_test_db(monkeypatch, test_pool):
    """Attach Neon test pool and truncate all tables + reset brute-force state per test."""
    monkeypatch.setattr(pg_module, "_pool", test_pool)
    _login_attempts.clear()
    _lockouts.clear()
    db = pg_module.PostgresDB(test_pool)
    await db.execute(_TRUNCATE_SQL)
    yield db
    await db.execute(_TRUNCATE_SQL)


@pytest_asyncio.fixture
async def client():
    """Async HTTP test client."""
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac


@pytest_asyncio.fixture
async def db():
    """Get the test database handle."""
    return pg_module.get_database()


@pytest_asyncio.fixture
async def registered_user(client: AsyncClient):
    """Register a test user and return the response data."""
    response = await client.post(
        "/api/v1/auth/register",
        json={
            "email": "test@example.com",
            "password": "TestPass123!",
            "full_name": "Test User",
            "role": "athlete",
        },
    )
    return response.json()


@pytest_asyncio.fixture
async def auth_tokens(client: AsyncClient, registered_user):
    """Login and return access + refresh tokens."""
    response = await client.post(
        "/api/v1/auth/login",
        json={
            "email": "test@example.com",
            "password": "TestPass123!",
        },
    )
    return response.json()


@pytest_asyncio.fixture
async def auth_headers(auth_tokens):
    """Return Authorization headers for authenticated requests."""
    return {"Authorization": f"Bearer {auth_tokens['access_token']}"}
