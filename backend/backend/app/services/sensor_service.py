"""
services/sensor_service.py — Sensor batch ingestion with per-item validation.

CRITICAL PATH: a single malformed sensor packet must never 500 the whole
batch.  We validate item-by-item, insert valid ones, and return a per-item
result summary (accepted/rejected + reason).
"""

from __future__ import annotations

import logging
from datetime import datetime, timezone

from app.db.postgres import PostgresDB
from pydantic import ValidationError

from app.models.sensor import (
    SensorBatchResponse,
    SensorPacket,
    SensorPacketResult,
)
from app.repositories.sensor_repo import SensorRepository

logger = logging.getLogger(__name__)


class SensorService:
    def __init__(self, db: PostgresDB):
        self.repo = SensorRepository(db)

    async def process_batch(
        self,
        athlete_id: str,
        raw_packets: list[dict],
    ) -> SensorBatchResponse:
        """
        Validate each packet independently.  Insert valid ones.
        Return per-item results so the client knows exactly what
        was accepted and what was rejected (and why).
        """
        results: list[SensorPacketResult] = []
        valid_docs: list[dict] = []
        now = datetime.now(timezone.utc)

        for idx, raw in enumerate(raw_packets):
            try:
                packet = SensorPacket(**raw)
                doc = {
                    "athlete_id": athlete_id,
                    "gs": packet.gs,
                    "sc": packet.sc,
                    "sl": packet.sl,
                    "pa": packet.pa,
                    "ts": packet.ts,
                    "received_at": now,
                }
                if packet.hr is not None:
                    doc["hr"] = packet.hr
                if packet.emg is not None:
                    doc["emg"] = packet.emg
                valid_docs.append(doc)
                results.append(
                    SensorPacketResult(index=idx, accepted=True)
                )
            except (ValidationError, TypeError, ValueError) as exc:
                # Extract a readable error message
                if isinstance(exc, ValidationError):
                    errors = exc.errors()
                    reason = "; ".join(
                        f"{e['loc'][-1]}: {e['msg']}" for e in errors
                    )
                else:
                    reason = str(exc)
                results.append(
                    SensorPacketResult(
                        index=idx, accepted=False, reason=reason
                    )
                )

        # Bulk insert valid packets
        accepted_count = 0
        if valid_docs:
            accepted_count = await self.repo.insert_many(valid_docs)

        rejected_count = len(raw_packets) - accepted_count

        return SensorBatchResponse(
            total=len(raw_packets),
            accepted=accepted_count,
            rejected=rejected_count,
            results=results,
        )

    async def get_athlete_data(
        self,
        athlete_id: str,
        limit: int = 500,
        skip: int = 0,
        ts_from: int | None = None,
        ts_to: int | None = None,
    ) -> list[dict]:
        return await self.repo.find_by_athlete(
            athlete_id, limit=limit, skip=skip, ts_from=ts_from, ts_to=ts_to
        )
