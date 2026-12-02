"""
models/protocol_audit.py — Protocol audit log schemas.

Collection: protocol_audit_log
Immutable by design — insert-only, never updated or deleted.
"""

from __future__ import annotations

from datetime import datetime

from pydantic import BaseModel, Field

from app.models.common import PyObjectId


class ProtocolAuditLogEntry(BaseModel):
    """
    One audit record in the protocol_audit_log collection.

    Captures who changed a protocol, when, and exactly what
    the previous and new values were.
    """

    id: PyObjectId = Field(alias="_id")
    protocol_id: str
    athlete_id: str
    changed_by_user_id: str
    changed_at: datetime
    previous_values: dict  # Snapshot of changed fields before update
    new_values: dict  # The new values applied

    model_config = {"populate_by_name": True}
