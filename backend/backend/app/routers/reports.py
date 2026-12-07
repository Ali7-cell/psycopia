"""
routers/reports.py — Streaming CSV exports + Single-Patient & Combined Caseload PDF reports.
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


@router.get(
    "/caseload-pdf",
    dependencies=[Depends(require_role("therapist", "researcher"))],
)
async def generate_caseload_pdf_report(
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist", "researcher")),
):
    """
    Generate a combined multi-patient PDF report covering all patients in the
    therapist's caseload or the researcher's full study cohort.
    """
    service = ReportService(db)
    therapist_id = (
        current_user["sub"] if current_user.get("role") == "therapist" else None
    )
    pdf_bytes = await service.generate_caseload_pdf(therapist_id=therapist_id)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": "attachment; filename=psycopia_all_patients_report.pdf"
        },
    )


@router.get("/sensor-csv/{athlete_id}")
async def export_sensor_csv(
    athlete_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    """
    Stream raw timestamped sensor data for an athlete as CSV.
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
    Generate a clinical & sensor PDF dossier for a single athlete.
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
