"""
repositories/user_repo.py — PostgreSQL data access for the `users` table.
"""

from __future__ import annotations

import logging
from typing import Optional

from psycopg.errors import UniqueViolation

from app.core.exceptions import DatabaseError, DuplicateError, NotFoundError
from app.db.postgres import PostgresDB, validate_uuid

logger = logging.getLogger(__name__)

_UPDATABLE_COLS = {
    "email",
    "full_name",
    "password_hash",
    "specialty",
    "license_number",
    "phone",
    "is_active",
}


class UserRepository:
    def __init__(self, db: PostgresDB):
        self.db = db

    async def find_by_email(self, email: str) -> Optional[dict]:
        """Case-insensitive email lookup using idx_users_email_lower."""
        try:
            return await self.db.fetch_one(
                "SELECT * FROM users WHERE LOWER(email) = LOWER(%s) LIMIT 1",
                (email.strip(),),
            )
        except Exception as exc:
            logger.exception("DB error in find_by_email")
            raise DatabaseError() from exc

    async def find_by_id(self, user_id: str) -> Optional[dict]:
        uid = validate_uuid(user_id, "user ID")
        try:
            return await self.db.fetch_one(
                "SELECT * FROM users WHERE id = %s LIMIT 1",
                (uid,),
            )
        except Exception as exc:
            logger.exception("DB error in find_by_id")
            raise DatabaseError() from exc

    async def create(self, user_data: dict) -> dict:
        """Insert a new user. Raises DuplicateError if email already exists."""
        try:
            row = await self.db.fetch_one(
                """
                INSERT INTO users (email, password_hash, full_name, role, specialty, license_number, phone)
                VALUES (%s, %s, %s, %s, %s, %s, %s)
                RETURNING *
                """,
                (
                    user_data["email"].lower().strip(),
                    user_data["password_hash"],
                    user_data["full_name"],
                    user_data["role"],
                    user_data.get("specialty"),
                    user_data.get("license_number"),
                    user_data.get("phone"),
                ),
            )
            return row  # type: ignore[return-value]
        except UniqueViolation as exc:
            raise DuplicateError("A user with this email already exists") from exc
        except Exception as exc:
            logger.exception("DB error in user create")
            raise DatabaseError() from exc

    async def update(self, user_id: str, update_data: dict) -> dict:
        uid = validate_uuid(user_id, "user ID")
        fields = {k: v for k, v in update_data.items() if k in _UPDATABLE_COLS}
        if "email" in fields and fields["email"] is not None:
            fields["email"] = fields["email"].lower().strip()
        if not fields:
            existing = await self.find_by_id(user_id)
            if existing is None:
                raise NotFoundError("User not found")
            return existing

        set_clauses = [f"{col} = %s" for col in fields]
        set_clauses.append("updated_at = now()")
        params = list(fields.values()) + [uid]

        try:
            row = await self.db.fetch_one(
                f"UPDATE users SET {', '.join(set_clauses)} WHERE id = %s RETURNING *",
                params,
            )
            if row is None:
                raise NotFoundError("User not found")
            return row
        except (NotFoundError,):
            raise
        except UniqueViolation as exc:
            raise DuplicateError("A user with this email already exists") from exc
        except Exception as exc:
            logger.exception("DB error in user update")
            raise DatabaseError() from exc
