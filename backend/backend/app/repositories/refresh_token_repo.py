"""
repositories/refresh_token_repo.py — PostgreSQL data access for `refresh_tokens`.
"""

from __future__ import annotations

import logging
from datetime import datetime
from typing import Optional

from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)


class RefreshTokenRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def insert(
        self,
        token_hash: str,
        user_id: str,
        expires_at: datetime,
    ) -> dict:
        """Store a new refresh token hash with is_used=FALSE."""
        uid = validate_uuid(user_id, "user ID")
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO refresh_tokens (token_hash, user_id, expires_at)
                VALUES (%s, %s, %s)
                RETURNING *
                """,
                (token_hash, uid, expires_at),
            )
            return row  # type: ignore[return-value]
        except Exception as exc:
            logger.exception("DB error in refresh token insert")
            raise DatabaseError() from exc

    async def find_by_hash(self, token_hash: str) -> Optional[dict]:
        """Look up a token record by its SHA-256 hash."""
        try:
            return await self.db.fetch_one(
                "SELECT * FROM refresh_tokens WHERE token_hash = %s LIMIT 1",
                (token_hash,),
            )
        except Exception as exc:
            logger.exception("DB error in refresh token find_by_hash")
            raise DatabaseError() from exc

    async def mark_used(
        self,
        token_hash: str,
        replaced_by_hash: str,
    ) -> None:
        """Mark token as used during rotation (supports reuse detection)."""
        try:
            await self.db.execute(
                """
                UPDATE refresh_tokens
                SET is_used = TRUE,
                    used_at = now(),
                    replaced_by_token_hash = %s
                WHERE token_hash = %s
                """,
                (replaced_by_hash, token_hash),
            )
        except Exception as exc:
            logger.exception("DB error in refresh token mark_used")
            raise DatabaseError() from exc

    async def delete_by_hash(self, token_hash: str) -> None:
        """Hard-delete a single token on logout."""
        try:
            await self.db.execute(
                "DELETE FROM refresh_tokens WHERE token_hash = %s",
                (token_hash,),
            )
        except Exception as exc:
            logger.exception("DB error in refresh token delete_by_hash")
            raise DatabaseError() from exc

    async def delete_all_for_user(self, user_id: str) -> int:
        """Bulk hard-delete ALL refresh tokens for a user (on token reuse)."""
        uid = validate_uuid(user_id, "user ID")
        try:
            return await self.db.execute(
                "DELETE FROM refresh_tokens WHERE user_id = %s",
                (uid,),
            )
        except Exception as exc:
            logger.exception("DB error in refresh token delete_all_for_user")
            raise DatabaseError() from exc
