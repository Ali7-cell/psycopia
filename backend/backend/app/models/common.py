"""
models/common.py — Shared Pydantic utilities.

PyObjectId: UUID-backed string identifier that serialises cleanly as str
and raises clear validation errors on invalid IDs.
"""

from __future__ import annotations

import uuid
from typing import Any

from pydantic import GetCoreSchemaHandler, GetJsonSchemaHandler
from pydantic.json_schema import JsonSchemaValue
from pydantic_core import CoreSchema, core_schema


class PyObjectId(str):
    """
    String UUID identifier type (kept named PyObjectId for API/model compatibility).

    • Stored internally as a normalized lowercase UUID string.
    • Serialises as str in JSON.
    """

    @classmethod
    def __get_pydantic_core_schema__(
        cls,
        _source_type: Any,
        _handler: GetCoreSchemaHandler,
    ) -> CoreSchema:
        return core_schema.no_info_plain_validator_function(
            cls.validate,
            serialization=core_schema.to_string_ser_schema(),
        )

    @classmethod
    def __get_pydantic_json_schema__(
        cls,
        _schema: CoreSchema,
        handler: GetJsonSchemaHandler,
    ) -> JsonSchemaValue:
        return {"type": "string", "format": "uuid"}

    @classmethod
    def validate(cls, value: Any) -> "PyObjectId":
        if isinstance(value, uuid.UUID):
            return cls(str(value))
        if isinstance(value, str):
            try:
                parsed = uuid.UUID(value)
            except (ValueError, TypeError, AttributeError):
                raise ValueError(f"Invalid ID format: {value!r}")
            return cls(str(parsed))
        raise ValueError(f"Cannot convert {type(value)} to UUID")


def new_object_id() -> PyObjectId:
    """Generate a new UUID string ID."""
    return PyObjectId(str(uuid.uuid4()))
