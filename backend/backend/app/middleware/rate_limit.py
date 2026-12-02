"""
middleware/rate_limit.py — In-memory sliding-window rate limiter.

Single-instance only — see README "Scaling Limitation".

Two separate limiters:
1. Sensor upload: per athlete_id (prevents runaway upload loops)
2. Login: handled via security.py brute-force tracker (separate module)

⚠️ These in-memory limiters are per-process.  Multiple instances would
each have independent counters, allowing attackers to bypass limits by
hitting different instances.
"""

from __future__ import annotations

import logging
import time
from collections import defaultdict

from fastapi import HTTPException, Request, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.responses import Response

logger = logging.getLogger(__name__)

# Sensor upload: max 20 requests per 60 seconds per athlete
_SENSOR_MAX_REQUESTS = 20
_SENSOR_WINDOW_SECONDS = 60

# {key: [timestamp, ...]}
_sensor_requests: dict[str, list[float]] = defaultdict(list)


def _check_rate_limit(
    key: str,
    store: dict[str, list[float]],
    max_requests: int,
    window_seconds: float,
) -> None:
    """Sliding window check.  Raises 429 if over limit."""
    now = time.time()
    # Prune old entries
    store[key] = [ts for ts in store[key] if now - ts < window_seconds]
    if len(store[key]) >= max_requests:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Rate limit exceeded. Please try again later.",
        )
    store[key].append(now)


class SensorRateLimitMiddleware(BaseHTTPMiddleware):
    """Rate-limit the sensor upload endpoint per athlete."""

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        # Only apply to the sensor upload path
        if (
            request.url.path == "/api/v1/sensors/upload"
            and request.method == "POST"
        ):
            # Extract athlete_id from the JWT sub claim
            # (Already decoded by the auth dependency, but we do a lightweight
            #  check here at the middleware level using the Authorization header)
            from app.core.security import decode_token

            auth_header = request.headers.get("authorization", "")
            if auth_header.startswith("Bearer "):
                try:
                    token = auth_header[7:]
                    payload = decode_token(token)
                    athlete_key = f"sensor:{payload.get('sub', 'unknown')}"
                    _check_rate_limit(
                        athlete_key,
                        _sensor_requests,
                        _SENSOR_MAX_REQUESTS,
                        _SENSOR_WINDOW_SECONDS,
                    )
                except HTTPException as exc:
                    return JSONResponse(
                        status_code=exc.status_code,
                        content={"error": True, "detail": exc.detail},
                    )
                except Exception:
                    pass  # Let the actual auth dependency handle bad tokens

        return await call_next(request)
