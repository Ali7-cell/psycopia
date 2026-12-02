"""
repositories/invite_repo.py — PostgreSQL data access for `invites`.
"""

from __future__ import annotations

import logging
import secrets
from datetime import datetime, timedelta, timezone

from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)


class InviteRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def create(
        self,
        email: str,
        therapist_id: str,
        expires_hours: int = 72,
    ) -> dict:
        """Create a new invite with a cryptographically secure token."""
        tid = validate_uuid(therapist_id, "therapist ID")
        token = secrets.token_urlsafe(32)
        expires_at = datetime.now(timezone.utc) + timedelta(hours=expires_hours)
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO invites (email, therapist_id, token, status, expires_at)
                VALUES (%s, %s, %s, 'pending', %s)
                RETURNING *
                """,
                (email.lower().strip(), tid, token, expires_at),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in invite create")
            raise DatabaseError() from exc

    async def find_by_token(self, token: str) -> dict | None:
        """Look up an invite by its token string."""
        try:
            return await self.db.fetch_one(
                "SELECT * FROM invites WHERE token = %s LIMIT 1",
                (token,),
            )
        except Exception as exc:
            logger.exception("DB error in invite find_by_token")
            raise DatabaseError() from exc

    async def find_pending_by_email(self, email: str) -> dict | None:
        """Find the most recent pending invite for the given email."""
        try:
            return await self.db.fetch_one(
                """
                SELECT * FROM invites
                WHERE LOWER(email) = LOWER(%s) AND status = 'pending'
                ORDER BY created_at DESC
                LIMIT 1
                """,
                (email.strip(),),
            )
        except Exception as exc:
            logger.exception("DB error in invite find_pending_by_email")
            raise DatabaseError() from exc

    async def mark_accepted(self, token: str) -> None:
        """Mark an invite as accepted."""
        try:
            await self.db.execute(
                """
                UPDATE invites
                SET status = 'accepted', accepted_at = now()
                WHERE token = %s
                """,
                (token,),
            )
        except Exception as exc:
            logger.exception("DB error in invite mark_accepted")
            raise DatabaseError() from exc
