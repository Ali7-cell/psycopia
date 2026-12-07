"""
core/exceptions.py — Custom exception classes and global exception handlers.

Every handler logs the full traceback server-side but returns a safe,
generic JSON body to the client (never leaks stack traces or internals).
"""

from __future__ import annotations

import logging
import traceback
import uuid

from fastapi import FastAPI, Request, status
from fastapi.responses import JSONResponse

logger = logging.getLogger(__name__)


# ── Custom exception classes ─────────────────────────────────────────

class AppError(Exception):
    """Base for all application exceptions."""

    def __init__(self, detail: str = "An error occurred", status_code: int = 500):
        self.detail = detail
        self.status_code = status_code
        super().__init__(detail)


class NotFoundError(AppError):
    def __init__(self, detail: str = "Resource not found"):
        super().__init__(detail=detail, status_code=status.HTTP_404_NOT_FOUND)


class DuplicateError(AppError):
    def __init__(self, detail: str = "Resource already exists"):
        super().__init__(detail=detail, status_code=status.HTTP_409_CONFLICT)


class InvalidObjectIdError(AppError):
    def __init__(self, detail: str = "Invalid ID format"):
        super().__init__(detail=detail, status_code=status.HTTP_400_BAD_REQUEST)


class ValidationError(AppError):
    def __init__(self, detail: str = "Invalid request parameters"):
        super().__init__(detail=detail, status_code=status.HTTP_400_BAD_REQUEST)


class AuthError(AppError):
    def __init__(self, detail: str = "Authentication failed"):
        super().__init__(detail=detail, status_code=status.HTTP_401_UNAUTHORIZED)


class ForbiddenError(AppError):
    def __init__(self, detail: str = "Insufficient permissions"):
        super().__init__(detail=detail, status_code=status.HTTP_403_FORBIDDEN)


class DatabaseError(AppError):
    def __init__(self, detail: str = "Database unavailable"):
        super().__init__(
            detail=detail,
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        )


class RateLimitError(AppError):
    def __init__(self, detail: str = "Too many requests"):
        super().__init__(
            detail=detail,
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
        )


# ── Global exception handlers ───────────────────────────────────────

def _build_error_response(
    request: Request,
    status_code: int,
    detail: str,
    request_id: str | None = None,
) -> JSONResponse:
    """Standard error envelope."""
    rid = request_id or request.state.__dict__.get("request_id", str(uuid.uuid4()))
    return JSONResponse(
        status_code=status_code,
        content={
            "error": True,
            "detail": detail,
            "request_id": rid,
        },
    )


def register_exception_handlers(app: FastAPI) -> None:
    """Attach all custom exception handlers to the FastAPI app."""

    @app.exception_handler(AppError)
    async def app_error_handler(request: Request, exc: AppError) -> JSONResponse:
        logger.error(
            "AppError [%s]: %s | path=%s",
            exc.status_code,
            exc.detail,
            request.url.path,
        )
        return _build_error_response(request, exc.status_code, exc.detail)

    @app.exception_handler(Exception)
    async def unhandled_exception_handler(
        request: Request,
        exc: Exception,
    ) -> JSONResponse:
        """
        Catch-all for truly unexpected errors.
        Log the full traceback server-side, return a generic message to client.
        """
        tb = traceback.format_exception(type(exc), exc, exc.__traceback__)
        logger.critical(
            "Unhandled exception on %s %s:\n%s",
            request.method,
            request.url.path,
            "".join(tb),
        )
        return _build_error_response(
            request,
            status.HTTP_500_INTERNAL_SERVER_ERROR,
            "Internal server error",
        )
