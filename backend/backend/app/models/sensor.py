"""
models/sensor.py — BLE sensor data schemas.

Collection: sensor_data

Field abbreviations match the BLE packet format from ESP32+BNO055:
  gs = gait speed (m/s), sc = step count, sl = stride length (m),
  pa = posture angle (degrees), ts = unix timestamp from device.
"""

from __future__ import annotations

import time
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field, field_validator

from app.models.common import PyObjectId

# Physiological range limits — reject obvious garbage data.
_MAX_GAIT_SPEED = 10.0  # m/s — Usain Bolt peaks at ~12, rehab patients ≪ this
_MAX_STRIDE_LENGTH = 3.0  # m — generous for rehab context
_MAX_POSTURE_ANGLE = 180.0  # degrees
_MAX_STEP_COUNT = 100_000  # per batch — sanity cap
_MAX_TIMESTAMP_AGE_DAYS = 30  # reject data older than 30 days


class SensorPacket(BaseModel):
    """
    A single sensor reading from the BLE wearable.

    Validated individually so one bad packet in a batch doesn't
    reject the entire upload.
    """

    gs: float = Field(..., description="Gait speed (m/s)")
    sc: int = Field(..., description="Step count")
    sl: float = Field(..., description="Stride length (m)")
    pa: float = Field(..., description="Posture angle (degrees)")
    ts: int = Field(..., description="Unix timestamp from device")
    hr: Optional[int] = Field(
        default=None,
        description="Heart rate (bpm) — optional hardware channel",
    )
    emg: Optional[list[float]] = Field(
        default=None,
        description="sEMG muscle activation readings — optional hardware channel",
    )

    @field_validator("hr")
    @classmethod
    def heart_rate_range(cls, v: Optional[int]) -> Optional[int]:
        if v is not None and (v < 30 or v > 220):
            raise ValueError(f"Heart rate must be between 30 and 220 bpm, got {v}")
        return v

    @field_validator("emg")
    @classmethod
    def emg_readings_valid(
        cls, v: Optional[list[float]]
    ) -> Optional[list[float]]:
        if v is not None:
            if not v:
                raise ValueError("EMG reading list cannot be empty when provided")
            for val in v:
                if val < 0.0:
                    raise ValueError(f"EMG values must be non-negative, got {val}")
        return v

    @field_validator("gs")
    @classmethod
    def gait_speed_range(cls, v: float) -> float:
        if v < 0 or v > _MAX_GAIT_SPEED:
            raise ValueError(
                f"Gait speed must be 0–{_MAX_GAIT_SPEED} m/s, got {v}"
            )
        return v

    @field_validator("sl")
    @classmethod
    def stride_length_range(cls, v: float) -> float:
        if v < 0 or v > _MAX_STRIDE_LENGTH:
            raise ValueError(
                f"Stride length must be 0–{_MAX_STRIDE_LENGTH} m, got {v}"
            )
        return v

    @field_validator("pa")
    @classmethod
    def posture_angle_range(cls, v: float) -> float:
        if v < -_MAX_POSTURE_ANGLE or v > _MAX_POSTURE_ANGLE:
            raise ValueError(
                f"Posture angle must be within ±{_MAX_POSTURE_ANGLE}°, got {v}"
            )
        return v

    @field_validator("sc")
    @classmethod
    def step_count_range(cls, v: int) -> int:
        if v < 0 or v > _MAX_STEP_COUNT:
            raise ValueError(
                f"Step count must be 0–{_MAX_STEP_COUNT}, got {v}"
            )
        return v

    @field_validator("ts")
    @classmethod
    def timestamp_sanity(cls, v: int) -> int:
        now = int(time.time())
        if v > now + 60:  # Allow 60s clock drift
            raise ValueError("Timestamp is in the future")
        oldest = now - (_MAX_TIMESTAMP_AGE_DAYS * 86400)
        if v < oldest:
            raise ValueError(
                f"Timestamp is older than {_MAX_TIMESTAMP_AGE_DAYS} days"
            )
        return v


class SensorBatchRequest(BaseModel):
    """Batched sensor upload — the app sends packets every ~5 seconds."""

    packets: list[dict] = Field(
        ...,
        min_length=1,
        max_length=500,
        description="Array of raw sensor packet dicts",
    )


class SensorPacketResult(BaseModel):
    """Per-item result in the batch response."""

    index: int
    accepted: bool
    reason: Optional[str] = None


class SensorBatchResponse(BaseModel):
    """
    Response to a batch upload.

    Returns per-item results so the client knows which packets
    were accepted and which were rejected (and why).
    """

    total: int
    accepted: int
    rejected: int
    results: list[SensorPacketResult]


class SensorDataDocument(BaseModel):
    """Internal representation in the sensor_data collection."""

    id: PyObjectId = Field(alias="_id")
    athlete_id: str
    gs: float
    sc: int
    sl: float
    pa: float
    ts: int  # Device timestamp
    hr: Optional[int] = None
    emg: Optional[list[float]] = None
    received_at: datetime  # Server-side timestamp

    model_config = {"populate_by_name": True}
