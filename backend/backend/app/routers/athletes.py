"""
routers/athletes.py — Athlete profile CRUD (role-guarded).
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.security import get_current_user, require_role
from app.db.postgres import PostgresDB, get_database
from app.models.athlete import AthleteCreate, AthletePublic, AthleteUpdate, StudyGroupUpdate
from app.services.athlete_service import AthleteService

router = APIRouter(prefix="/api/v1/athletes", tags=["athletes"])


@router.post("/", response_model=AthletePublic, status_code=201)
async def create_athlete(
    body: AthleteCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AthleteService(db)
    return await service.create_profile(body.model_dump())


@router.get("/me", response_model=AthletePublic)
async def get_my_profile(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AthleteService(db)
    return await service.get_by_user_id(current_user["sub"])


@router.get("/{athlete_id}", response_model=AthletePublic)
async def get_athlete(
    athlete_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AthleteService(db)
    return await service.get_profile(athlete_id)


@router.put("/{athlete_id}", response_model=AthletePublic)
async def update_athlete(
    athlete_id: str,
    body: AthleteUpdate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AthleteService(db)
    return await service.update_profile(athlete_id, body.model_dump(exclude_unset=True))


@router.put(
    "/{athlete_id}/assign-therapist",
    response_model=AthletePublic,
    dependencies=[Depends(require_role("therapist", "researcher"))],
)
async def assign_therapist(
    athlete_id: str,
    therapist_id: str,
    db: PostgresDB = Depends(get_database),
):
    service = AthleteService(db)
    return await service.assign_therapist(athlete_id, therapist_id)


@router.put(
    "/{athlete_id}/study-group",
    response_model=AthletePublic,
    dependencies=[Depends(require_role("therapist", "researcher"))],
)
async def update_study_group(
    athlete_id: str,
    body: StudyGroupUpdate,
    db: PostgresDB = Depends(get_database),
):
    """
    Assign or update an athlete's RCT study group (intervention vs control).
    Guarded for therapists and researchers.
    """
    service = AthleteService(db)
    return await service.update_study_group(athlete_id, body.study_group)
