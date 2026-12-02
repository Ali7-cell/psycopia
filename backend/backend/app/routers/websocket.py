"""
routers/websocket.py — Real-time sensor data stream.

/api/v1/ws/sensor/{athlete_id}

Authentication: JWT via query param (?token=...) — validated BEFORE accept().
Query param chosen over custom headers because the browser WebSocket API
and Flutter's web_socket_channel cannot set custom headers on the initial
handshake request.

Authorization: only the athlete themselves or their assigned therapist
may subscribe to a given athlete's stream.

Design decision: the WebSocket is for LIVE VIEW only — the upload endpoint
(POST /sensors/upload) is the source of truth for persistence.  HTTP retries
are easier than WS delivery guarantees, so we don't persist via WS.
"""

from __future__ import annotations

import logging

from fastapi import APIRouter, Depends, WebSocket, WebSocketDisconnect, status

from app.core.security import decode_token
from app.db.postgres import PostgresDB, get_database
from app.repositories.athlete_repo import AthleteRepository

logger = logging.getLogger(__name__)

router = APIRouter(tags=["websocket"])

# Active connections: {athlete_id: [websocket, ...]}
_connections: dict[str, list[WebSocket]] = {}


async def _authenticate_ws(websocket: WebSocket) -> dict | None:
    """
    Validate JWT from query param BEFORE accepting the handshake.
    Returns the decoded payload, or None on failure.
    """
    token = websocket.query_params.get("token")
    if not token:
        return None
    try:
        payload = decode_token(token)
        return payload
    except Exception:
        return None


async def _authorize_ws(
    payload: dict,
    athlete_id: str,
    db: PostgresDB,
) -> bool:
    """
    Check that the authenticated user is either:
    1. The athlete themselves, or
    2. The therapist assigned to this athlete.
    """
    user_id = payload.get("sub")
    user_role = payload.get("role")

    # Athlete viewing their own stream
    repo = AthleteRepository(db)
    athlete = await repo.find_by_id(athlete_id)
    if athlete is None:
        return False

    if athlete.get("user_id") == user_id:
        return True

    # Assigned therapist viewing their patient's stream
    if user_role == "therapist" and athlete.get("assigned_therapist_id") == user_id:
        return True

    return False


@router.websocket("/api/v1/ws/sensor/{athlete_id}")
async def sensor_websocket(
    websocket: WebSocket,
    athlete_id: str,
    db: PostgresDB = Depends(get_database),
):
    # ── Authenticate BEFORE accept ───────────────────────────
    payload = await _authenticate_ws(websocket)
    if payload is None:
        await websocket.close(code=4001, reason="Authentication failed")
        return

    # ── Authorize BEFORE accept ──────────────────────────────
    authorized = await _authorize_ws(payload, athlete_id, db)
    if not authorized:
        await websocket.close(code=4003, reason="Not authorized for this athlete")
        return

    # ── Accept and manage connection ─────────────────────────
    await websocket.accept()
    if athlete_id not in _connections:
        _connections[athlete_id] = []
    _connections[athlete_id].append(websocket)

    logger.info(
        "WS connected: user=%s athlete=%s",
        payload.get("sub"),
        athlete_id,
    )

    try:
        while True:
            # Receive data from this connection (e.g. for live relay)
            data = await websocket.receive_json()
            # Broadcast to all subscribers of this athlete
            for conn in _connections.get(athlete_id, []):
                if conn != websocket:
                    try:
                        await conn.send_json(data)
                    except Exception:
                        pass  # Dead connection, will be cleaned on disconnect
    except WebSocketDisconnect:
        logger.info(
            "WS disconnected: user=%s athlete=%s",
            payload.get("sub"),
            athlete_id,
        )
    except Exception:
        logger.exception("WS error for athlete %s", athlete_id)
    finally:
        # Clean up
        if athlete_id in _connections:
            _connections[athlete_id] = [
                c for c in _connections[athlete_id] if c != websocket
            ]
            if not _connections[athlete_id]:
                del _connections[athlete_id]
