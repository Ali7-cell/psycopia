"""
services/protocol_service.py — Protocol CRUD with audit trail.

Therapist-only.  Every adjustment captures a previous_values snapshot
and writes an immutable entry to protocol_audit_log.
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone

from app.db.postgres import PostgresDB

from app.core.exceptions import NotFoundError
from app.repositories.protocol_audit_repo import ProtocolAuditRepository
from app.repositories.protocol_repo import ProtocolRepository

logger = logging.getLogger(__name__)

# Fields that are tracked for audit purposes
_AUDITABLE_FIELDS = {
    "title", "description", "phase", "exercises",
    "frequency_per_week", "duration_weeks", "notes", "is_active",
}


class ProtocolService:
    def __init__(self, db: PostgresDB):
        self.repo = ProtocolRepository(db)
        self.audit_repo = ProtocolAuditRepository(db)

    async def create_protocol(
        self, data: dict, therapist_id: str
    ) -> dict:
        data["therapist_id"] = therapist_id
        return await self.repo.create(data)

    async def get_protocol(self, protocol_id: str) -> dict:
        result = await self.repo.find_by_id(protocol_id)
        if result is None:
            raise NotFoundError("Protocol not found")
        return result

    async def get_for_athlete(
        self, athlete_id: str, active_only: bool = True
    ) -> list[dict]:
        return await self.repo.find_by_athlete(athlete_id, active_only=active_only)

    async def update_protocol(
        self,
        protocol_id: str,
        update_data: dict,
        changed_by_user_id: str,
    ) -> dict:
        """
        Update a protocol and write an audit entry.

        Captures the previous values of changed fields before applying
        the update, then writes an immutable audit record.
        """
        # Fetch current state for the audit snapshot
        current = await self.get_protocol(protocol_id)

        # Compute diff — only auditable fields that actually changed
        previous_values = {}
        new_values = {}
        for field in _AUDITABLE_FIELDS:
            if field in update_data and update_data[field] != current.get(field):
                previous_values[field] = current.get(field)
                new_values[field] = update_data[field]

        # Apply update
        updated = await self.repo.update(protocol_id, update_data)

        # Write audit entry (only if something actually changed)
        if previous_values:
            await self.audit_repo.insert_audit_entry(
                protocol_id=protocol_id,
                athlete_id=current["athlete_id"],
                changed_by_user_id=changed_by_user_id,
                previous_values=previous_values,
                new_values=new_values,
            )

        return updated

    async def get_audit_history(
        self, athlete_id: str, limit: int = 100
    ) -> list[dict]:
        return await self.audit_repo.get_audit_history(athlete_id, limit=limit)

    async def get_protocol_audit(
        self, protocol_id: str, limit: int = 100
    ) -> list[dict]:
        return await self.audit_repo.get_audit_history_for_protocol(
            protocol_id, limit=limit
        )
