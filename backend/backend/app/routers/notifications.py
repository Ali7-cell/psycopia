"""
routers/notifications.py — FCM device token management.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.security import get_current_user
from app.db.postgres import PostgresDB, get_database
from app.models.notification import DeviceTokenUpdate
from app.services.athlete_service import AthleteService

router = APIRouter(prefix="/api/v1/notifications", tags=["notifications"])


@router.put("/device-token", status_code=200)
async def update_device_token(
    body: DeviceTokenUpdate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """Register or update the FCM device token for the authenticated athlete."""
    service = AthleteService(db)
    athlete = await service.get_by_user_id(current_user["sub"])
    await service.update_fcm_token(str(athlete["_id"]), body.device_token)
    return {"message": "Device token updated"}
