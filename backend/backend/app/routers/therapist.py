"""
routers/therapist.py — Therapist dashboard, patient alerts, invites & profile endpoints.
"""

from __future__ import annotations

from typing import Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, EmailStr

from app.core.security import require_role
from app.db.postgres import PostgresDB, get_database
from app.models.invite import InviteCreate, InvitePublic
from app.models.user import UserPublic
from app.repositories.invite_repo import InviteRepository
from app.services.auth_service import AuthService
from app.services.therapist_service import TherapistService

router = APIRouter(
    prefix="/api/v1/therapist",
    tags=["therapist"],
    dependencies=[Depends(require_role("therapist"))],
)


class TherapistProfileUpdate(BaseModel):
    full_name: Optional[str] = None
    email: Optional[EmailStr] = None
    specialty: Optional[str] = None
    license_number: Optional[str] = None
    phone: Optional[str] = None


def _format_patient(doc: dict) -> dict:
    d = dict(doc)
    if "_id" in d:
        d["id"] = str(d["_id"])
        d["_id"] = str(d["_id"])
    return d


@router.get("/patients")
async def get_my_patients(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    """Return only patients assigned to this therapist."""
    service = TherapistService(db)
    patients = await service.get_patients(current_user["sub"])
    formatted = [_format_patient(p) for p in patients]
    return {"data": formatted, "count": len(formatted)}


@router.get("/patients/alerts")
async def get_patients_with_alerts(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    """
    Return patients with missed-session alerts.
    Alert: missed 2+ sessions in the last 7 days (computed, not stale flag).
    """
    service = TherapistService(db)
    patients = await service.get_patients_with_alerts(current_user["sub"])
    formatted = [_format_patient(p) for p in patients]
    return {"data": formatted, "count": len(formatted)}


@router.post("/invites", response_model=InvitePublic, status_code=201)
async def create_invite(
    body: InviteCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    """
    Create an invite for an athlete.
    Generates a secure token link for the athlete to register/link.
    """
    invite_repo = InviteRepository(db)
    invite = await invite_repo.create(
        email=body.email,
        therapist_id=current_user["sub"],
    )
    return InvitePublic(
        id=str(invite["_id"]),
        email=invite["email"],
        therapist_id=invite["therapist_id"],
        token=invite["token"],
        status=invite["status"],
        created_at=invite["created_at"],
        expires_at=invite["expires_at"],
    )


@router.get("/me", response_model=UserPublic)
async def get_therapist_profile(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    """Get the current logged-in therapist's profile."""
    auth_service = AuthService(db)
    return await auth_service.get_user_by_id(current_user["sub"])


@router.put("/me", response_model=UserPublic)
async def update_therapist_profile(
    body: TherapistProfileUpdate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    """Update the current therapist's professional profile."""
    from app.repositories.user_repo import UserRepository

    user_repo = UserRepository(db)
    update_data = body.model_dump(exclude_unset=True)
    if update_data:
        return await user_repo.update(current_user["sub"], update_data)
    return await AuthService(db).get_user_by_id(current_user["sub"])
