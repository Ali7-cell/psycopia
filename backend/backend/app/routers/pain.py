"""
routers/pain.py — Pain log CRUD.  NPRS 0-10 enforced via Pydantic model.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.security import get_current_user
from app.db.postgres import PostgresDB, get_database
from app.models.pain import PainLogCreate, PainLogPublic
from app.services.pain_service import PainService

router = APIRouter(prefix="/api/v1/pain", tags=["pain"])


@router.post("/", response_model=PainLogPublic, status_code=201)
async def create_pain_log(
    body: PainLogCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = PainService(db)
    return await service.create_log(body.model_dump())


@router.get("/{pain_id}", response_model=PainLogPublic)
async def get_pain_log(
    pain_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = PainService(db)
    return await service.get_log(pain_id)


@router.get("/athlete/{athlete_id}")
async def get_athlete_pain_logs(
    athlete_id: str,
    limit: int = 100,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = PainService(db)
    logs = await service.get_logs_for_athlete(athlete_id, limit=limit)
    return {"data": logs, "count": len(logs)}
