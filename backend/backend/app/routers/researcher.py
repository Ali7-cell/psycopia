"""
routers/researcher.py — Researcher study dashboard & profile endpoints.
"""

from __future__ import annotations

from typing import Optional
from fastapi import APIRouter, Depends
from pydantic import BaseModel, EmailStr

from app.core.security import require_role
from app.db.postgres import PostgresDB, get_database
from app.models.user import UserPublic
from app.services.auth_service import AuthService
from app.services.researcher_service import ResearcherService

router = APIRouter(prefix="/api/v1/researcher", tags=["researcher"])


class ResearcherProfileUpdate(BaseModel):
    full_name: Optional[str] = None
    email: Optional[EmailStr] = None


@router.get(
    "/dashboard",
    dependencies=[Depends(require_role("researcher"))],
)
async def get_study_dashboard(
    db: PostgresDB = Depends(get_database),
):
    """
    Get aggregated study statistics and comparative intervention vs control metrics.
    Guarded for researcher role.
    """
    service = ResearcherService(db)
    return await service.get_dashboard_metrics()


@router.get(
    "/athletes",
    dependencies=[Depends(require_role("researcher"))],
)
async def list_study_athletes(
    db: PostgresDB = Depends(get_database),
):
    """List enrolled athletes for researcher data export."""
    athletes = await ResearcherService(db).athlete_repo.find_all(limit=500)
    formatted = [{**a, "id": str(a["id"]), "_id": str(a["id"])} for a in athletes]
    return {"data": formatted, "count": len(formatted)}


@router.get(
    "/me",
    response_model=UserPublic,
    dependencies=[Depends(require_role("researcher"))],
)
async def get_researcher_profile(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("researcher")),
):
    """
    Get current logged-in researcher profile.
    """
    auth_service = AuthService(db)
    return await auth_service.get_user_by_id(current_user["sub"])


@router.put(
    "/me",
    response_model=UserPublic,
    dependencies=[Depends(require_role("researcher"))],
)
async def update_researcher_profile(
    body: ResearcherProfileUpdate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("researcher")),
):
    """
    Update current logged-in researcher profile.
    """
    service = ResearcherService(db)
    return await service.update_profile(
        user_id=current_user["sub"],
        data=body.model_dump(exclude_unset=True),
    )
