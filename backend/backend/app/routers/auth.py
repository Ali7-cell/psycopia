"""
routers/auth.py — Authentication & user self-profile endpoints.

POST /register, /login, /refresh, /logout
GET  /me — fetch authenticated user profile
PUT  /me — update authenticated user profile (full_name, email, phone)
GET  /invite/{token} — validate an athlete invite token
"""

from __future__ import annotations

from datetime import datetime, timezone

from fastapi import APIRouter, Depends

from app.core.exceptions import NotFoundError
from app.core.security import get_current_user
from app.db.postgres import PostgresDB, get_database
from app.models.invite import InviteValidation
from app.models.user import (
    LoginRequest,
    RefreshRequest,
    TokenResponse,
    UserCreate,
    UserPublic,
    UserUpdate,
)
from app.repositories.invite_repo import InviteRepository
from app.repositories.user_repo import UserRepository
from app.services.auth_service import AuthService

router = APIRouter(prefix="/api/v1/auth", tags=["auth"])


@router.post("/register", response_model=UserPublic, status_code=201)
async def register(
    body: UserCreate,
    db: PostgresDB = Depends(get_database),
):
    service = AuthService(db)
    user = await service.register(
        email=body.email,
        password=body.password,
        full_name=body.full_name,
        role=body.role,
        invite_token=body.invite_token,
        phone=body.phone,
        sport=body.sport,
        age=body.age,
        gender=body.gender,
        pain_severity=body.pain_severity,
        pain_locations=body.pain_locations,
        specialty=body.specialty,
        license_number=body.license_number,
    )
    return user


@router.post("/login", response_model=TokenResponse)
async def login(
    body: LoginRequest,
    db: PostgresDB = Depends(get_database),
):
    """
    Brute-force protected. Same error message for wrong password,
    unknown email, or lockout — never leaks email existence.
    """
    service = AuthService(db)
    return await service.login(email=body.email, password=body.password)


@router.post("/refresh", response_model=TokenResponse)
async def refresh(
    body: RefreshRequest,
    db: PostgresDB = Depends(get_database),
):
    """
    Rotate refresh token with replay/theft detection.
    """
    service = AuthService(db)
    return await service.refresh(body.refresh_token)


@router.post("/logout", status_code=204)
async def logout(
    body: RefreshRequest,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AuthService(db)
    await service.logout(body.refresh_token)


@router.get("/me", response_model=UserPublic)
async def get_me(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """Return the authenticated user's public profile."""
    service = AuthService(db)
    return await service.get_user_by_id(current_user["sub"])


@router.put("/me", response_model=UserPublic)
async def update_me(
    body: UserUpdate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """Update the authenticated user's profile (name, email, phone, specialty)."""
    service = AuthService(db)
    return await service.update_user_profile(
        current_user["sub"], body.model_dump(exclude_unset=True)
    )


@router.get("/invite/{token}", response_model=InviteValidation)
async def validate_invite(
    token: str,
    db: PostgresDB = Depends(get_database),
):
    """
    Validate an athlete invite token.
    Returns invite details or 404 if invalid/expired.
    """
    invite_repo = InviteRepository(db)
    invite = await invite_repo.find_by_token(token)
    if invite is None:
        raise NotFoundError("Invite not found or invalid token")

    now = datetime.now(timezone.utc)
    if invite.get("status") != "pending":
        raise NotFoundError("Invite has already been used")
    expires_at = invite.get("expires_at")
    if expires_at:
        if expires_at.tzinfo is None:
            expires_at = expires_at.replace(tzinfo=timezone.utc)
        if expires_at < now:
            raise NotFoundError("Invite has expired")

    therapist_name = None
    user_repo = UserRepository(db)
    therapist = await user_repo.find_by_id(invite["therapist_id"])
    if therapist:
        therapist_name = therapist.get("full_name")

    return InviteValidation(
        email=invite["email"],
        therapist_id=invite["therapist_id"],
        therapist_name=therapist_name,
        status=invite["status"],
        expires_at=invite["expires_at"],
    )
