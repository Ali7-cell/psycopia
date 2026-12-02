"""
routers/sensors.py — Sensor data ingestion & query endpoints.

POST /api/v1/sensors/upload — batched, rate-limited per athlete.
GET  /api/v1/sensors/data/{athlete_id} — paginated sensor time-series.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.exceptions import NotFoundError
from app.core.security import get_current_user
from app.db.postgres import PostgresDB, get_database
from app.models.sensor import SensorBatchRequest, SensorBatchResponse
from app.repositories.athlete_repo import AthleteRepository
from app.services.sensor_service import SensorService

router = APIRouter(prefix="/api/v1/sensors", tags=["sensors"])


@router.post("/upload", response_model=SensorBatchResponse)
async def upload_sensor_batch(
    body: SensorBatchRequest,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """
    Receive batched sensor packets from the BLE wearable app.

    Resolves the authenticated user's athlete profile ID so sensor_data.athlete_id
    matches athletes.id consistently across reports, analytics, and WebSocket streams.
    """
    athlete = await AthleteRepository(db).find_by_user_id(current_user["sub"])
    if athlete is None:
        raise NotFoundError(
            "Athlete profile not found. Create an athlete profile before uploading sensor data."
        )
    athlete_id = str(athlete["id"])
    service = SensorService(db)
    return await service.process_batch(athlete_id, body.packets)


@router.get("/data/{athlete_id}")
async def get_sensor_data(
    athlete_id: str,
    limit: int = 500,
    skip: int = 0,
    ts_from: int | None = None,
    ts_to: int | None = None,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = SensorService(db)
    data = await service.get_athlete_data(
        athlete_id, limit=limit, skip=skip, ts_from=ts_from, ts_to=ts_to
    )
    return {"data": data, "count": len(data)}
