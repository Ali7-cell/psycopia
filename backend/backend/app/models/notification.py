"""
models/notification.py — FCM push notification schemas.
"""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models.common import PyObjectId


class DeviceTokenUpdate(BaseModel):
    """Request to register/update an athlete's FCM device token."""

    device_token: str = Field(..., min_length=10, max_length=500)


class NotificationLog(BaseModel):
    """Optional: track sent notifications for debugging."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    title: str
    body: str
    success: bool
    error_message: Optional[str] = None
    sent_at: datetime

    model_config = {"populate_by_name": True}
