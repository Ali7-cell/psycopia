"""
routers/reports.py — CSV export (streaming) + PDF report.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends
from fastapi.responses import Response, StreamingResponse

from app.core.security import get_current_user, require_role
from app.db.postgres import PostgresDB, get_database
from app.services.report_service import ReportService

router = APIRouter(prefix="/api/v1/reports", tags=["reports"])


@router.get(
    "/export/csv",
    dependencies=[Depends(require_role("researcher", "therapist"))],
)
async def export_study_csv(
    db: PostgresDB = Depends(get_database),
):
    """
    Stream full study cohort data as CSV for SPSS/statistical analysis.
    Guarded for researcher and therapist roles.
    """
    service = ReportService(db)
    return StreamingResponse(
        service.generate_study_csv(),
        media_type="text/csv",
        headers={
            "Content-Disposition": "attachment; filename=study_dataset_export.csv"
        },
    )


@router.get("/sensor-csv/{athlete_id}")
async def export_sensor_csv(
    athlete_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """
    Stream sensor data as CSV.  Uses async generator to avoid loading
    everything into memory — handles large datasets safely.
    """
    service = ReportService(db)
    return StreamingResponse(
        service.generate_sensor_csv(athlete_id),
        media_type="text/csv",
        headers={
            "Content-Disposition": f"attachment; filename=sensor_data_{athlete_id}.csv"
        },
    )


@router.get("/pdf/{athlete_id}")
async def generate_pdf_report(
    athlete_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """
    Generate a PDF report for an athlete.
    Handles empty dataset gracefully (no crash on zero data).
    """
    service = ReportService(db)
    pdf_bytes = await service.generate_athlete_pdf(athlete_id)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f"attachment; filename=report_{athlete_id}.pdf"
        },
    )
