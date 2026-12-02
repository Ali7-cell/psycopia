"""
tests/unit/test_sensor_validation.py — Sensor batch validation tests.

Tests the critical requirement: a single malformed packet must NOT
reject the entire batch or cause a 500.
"""

from __future__ import annotations

import time

import pytest

from app.models.sensor import SensorPacket


class TestSensorPacketValidation:
    """Direct model validation (no DB needed)."""

    def test_valid_packet(self):
        packet = SensorPacket(gs=1.2, sc=45, sl=0.8, pa=12.5, ts=int(time.time()) - 10)
        assert packet.gs == 1.2

    def test_negative_gait_speed(self):
        with pytest.raises(Exception):
            SensorPacket(gs=-1.0, sc=45, sl=0.8, pa=12.5, ts=int(time.time()))

    def test_gait_speed_too_high(self):
        with pytest.raises(Exception):
            SensorPacket(gs=15.0, sc=45, sl=0.8, pa=12.5, ts=int(time.time()))

    def test_negative_stride_length(self):
        with pytest.raises(Exception):
            SensorPacket(gs=1.0, sc=45, sl=-0.5, pa=12.5, ts=int(time.time()))

    def test_stride_length_too_high(self):
        with pytest.raises(Exception):
            SensorPacket(gs=1.0, sc=45, sl=5.0, pa=12.5, ts=int(time.time()))

    def test_posture_angle_out_of_range(self):
        with pytest.raises(Exception):
            SensorPacket(gs=1.0, sc=45, sl=0.8, pa=200.0, ts=int(time.time()))

    def test_future_timestamp(self):
        with pytest.raises(Exception):
            SensorPacket(gs=1.0, sc=45, sl=0.8, pa=12.5, ts=int(time.time()) + 3600)

    def test_ancient_timestamp(self):
        with pytest.raises(Exception):
            SensorPacket(gs=1.0, sc=45, sl=0.8, pa=12.5, ts=1000000)

    def test_negative_step_count(self):
        with pytest.raises(Exception):
            SensorPacket(gs=1.0, sc=-1, sl=0.8, pa=12.5, ts=int(time.time()))


@pytest.mark.asyncio
class TestSensorBatchUpload:
    """Integration tests for the batch upload endpoint."""

    async def test_all_valid_packets(self, client, auth_headers):
        now = int(time.time())
        response = await client.post(
            "/api/v1/sensors/upload",
            json={
                "packets": [
                    {"gs": 1.0, "sc": 10, "sl": 0.5, "pa": 5.0, "ts": now - 1},
                    {"gs": 1.5, "sc": 20, "sl": 0.7, "pa": 8.0, "ts": now - 2},
                ]
            },
            headers=auth_headers,
        )
        assert response.status_code == 200
        data = response.json()
        assert data["total"] == 2
        assert data["accepted"] == 2
        assert data["rejected"] == 0

    async def test_all_invalid_packets(self, client, auth_headers):
        response = await client.post(
            "/api/v1/sensors/upload",
            json={
                "packets": [
                    {"gs": -1.0, "sc": 10, "sl": 0.5, "pa": 5.0, "ts": 1000},
                    {"gs": 20.0, "sc": -5, "sl": 0.7, "pa": 200.0, "ts": 999},
                ]
            },
            headers=auth_headers,
        )
        assert response.status_code == 200  # NOT 500!
        data = response.json()
        assert data["total"] == 2
        assert data["accepted"] == 0
        assert data["rejected"] == 2
        # Each result should have a reason
        for result in data["results"]:
            assert result["accepted"] is False
            assert result["reason"] is not None

    async def test_partial_failure(self, client, auth_headers):
        now = int(time.time())
        response = await client.post(
            "/api/v1/sensors/upload",
            json={
                "packets": [
                    {"gs": 1.0, "sc": 10, "sl": 0.5, "pa": 5.0, "ts": now - 1},  # Valid
                    {"gs": -99, "sc": 10, "sl": 0.5, "pa": 5.0, "ts": now},  # Invalid gs
                    {"gs": 0.8, "sc": 5, "sl": 0.3, "pa": 2.0, "ts": now - 3},  # Valid
                ]
            },
            headers=auth_headers,
        )
        assert response.status_code == 200
        data = response.json()
        assert data["total"] == 3
        assert data["accepted"] == 2
        assert data["rejected"] == 1
        # Check per-item results
        assert data["results"][0]["accepted"] is True
        assert data["results"][1]["accepted"] is False
        assert data["results"][2]["accepted"] is True

    async def test_corrupt_packet_format(self, client, auth_headers):
        """A packet with completely wrong structure should be rejected, not crash."""
        response = await client.post(
            "/api/v1/sensors/upload",
            json={
                "packets": [
                    {"garbage": "data", "not_a_field": 42},
                ]
            },
            headers=auth_headers,
        )
        assert response.status_code == 200  # NOT 500!
        data = response.json()
        assert data["rejected"] == 1
