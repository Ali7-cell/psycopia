"""
routers/protocols.py — Protocol CRUD with audit trail (therapist-only).
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.security import get_current_user, require_role
from app.db.postgres import PostgresDB, get_database
from app.models.protocol import ProtocolCreate, ProtocolPublic
from app.services.protocol_service import ProtocolService

router = APIRouter(prefix="/api/v1/protocols", tags=["protocols"])


@router.post(
    "/",
    response_model=ProtocolPublic,
    status_code=201,
    dependencies=[Depends(require_role("therapist"))],
)
async def create_protocol(
    body: ProtocolCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    service = ProtocolService(db)
    return await service.create_protocol(
        data=body.model_dump(),
        therapist_id=current_user["sub"],
    )


@router.get("/{protocol_id}", response_model=ProtocolPublic)
async def get_protocol(
    protocol_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = ProtocolService(db)
    return await service.get_protocol(protocol_id)


@router.get("/athlete/{athlete_id}")
async def get_athlete_protocols(
    athlete_id: str,
    active_only: bool = True,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = ProtocolService(db)
    protocols = await service.get_for_athlete(athlete_id, active_only=active_only)
    return {"data": protocols, "count": len(protocols)}


@router.put(
    "/{protocol_id}",
    response_model=ProtocolPublic,
    dependencies=[Depends(require_role("therapist"))],
)
async def update_protocol(
    protocol_id: str,
    body: ProtocolCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    """Update protocol — writes an audit trail entry automatically."""
    service = ProtocolService(db)
    return await service.update_protocol(
        protocol_id=protocol_id,
        update_data=body.model_dump(exclude_unset=True),
        changed_by_user_id=current_user["sub"],
    )


@router.get("/{protocol_id}/audit")
async def get_protocol_audit(
    protocol_id: str,
    limit: int = 100,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist", "researcher")),
):
    service = ProtocolService(db)
    history = await service.get_protocol_audit(protocol_id, limit=limit)
    return {"data": history, "count": len(history)}
