"""
routers/exercises.py — Exercise plan CRUD, per-item completion toggle,
prescription acknowledgment, and phase-based auto-generation.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.security import get_current_user
from app.db.postgres import PostgresDB, get_database
from app.models.exercise import ExerciseCreate, ExerciseItemToggle, ExercisePublic
from app.services.athlete_service import AthleteService
from app.services.exercise_service import ExerciseService

router = APIRouter(prefix="/api/v1/exercises", tags=["exercises"])


@router.post("/", response_model=ExercisePublic, status_code=201)
async def create_exercise_log(
    body: ExerciseCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = ExerciseService(db)
    return await service.create_log(body.model_dump())


@router.post("/auto-generate", response_model=ExercisePublic, status_code=201)
async def auto_generate_plan(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """
    Auto-generate an exercise plan based on the athlete's recovery_week.
    """
    athlete_service = AthleteService(db)
    athlete = await athlete_service.get_by_user_id(current_user["sub"])
    exercise_service = ExerciseService(db)
    return await exercise_service.auto_generate_plan(
        athlete_id=str(athlete["_id"]),
        recovery_week=athlete.get("recovery_week", 1),
        study_group=athlete.get("study_group"),
    )


@router.get("/athlete/{athlete_id}")
async def get_athlete_exercises(
    athlete_id: str,
    limit: int = 100,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = ExerciseService(db)
    logs = await service.get_logs_for_athlete(athlete_id, limit=limit)
    return {"data": logs, "count": len(logs)}


@router.put("/{exercise_id}/items/{item_index}", response_model=ExercisePublic)
async def toggle_exercise_item(
    exercise_id: str,
    item_index: int,
    body: ExerciseItemToggle,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """Mark or unmark a specific exercise item inside an exercise plan."""
    service = ExerciseService(db)
    return await service.toggle_exercise_item(
        exercise_id=exercise_id,
        item_index=item_index,
        completed=body.completed,
    )


@router.put("/{exercise_id}/acknowledge", response_model=ExercisePublic)
async def acknowledge_prescribed_plan(
    exercise_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """Mark a therapist-prescribed rehab/diet plan pop-up as viewed by the athlete."""
    service = ExerciseService(db)
    return await service.acknowledge_prescription(exercise_id)


@router.put("/{exercise_id}/complete", response_model=ExercisePublic)
async def mark_exercise_completed(
    exercise_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = ExerciseService(db)
    return await service.mark_completed(exercise_id)


@router.get("/{exercise_id}", response_model=ExercisePublic)
async def get_exercise_log(
    exercise_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = ExerciseService(db)
    return await service.get_log(exercise_id)
