"""
routers/assessments.py — Clinical assessment endpoints (therapist-only write).
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.core.security import get_current_user, require_role
from app.db.postgres import PostgresDB, get_database
from app.models.assessment import (
    AssessmentCreate,
    AssessmentInstrumentType,
    AssessmentPublic,
    AssessmentType,
)
from app.services.assessment_service import AssessmentService

router = APIRouter(prefix="/api/v1/assessments", tags=["assessments"])


SUPPORTED_INSTRUMENTS = [
    AssessmentInstrumentType(
        id="inst-lysholm",
        type=AssessmentType.LYSHOLM,
        name="Lysholm Knee Scoring Scale",
        description="Evaluates limp, support, locking, instability, pain, swelling, stair climbing, & squatting.",
        duration_estimate="5–8 mins",
        score_range="0–100 points",
        max_score=100.0,
        items_count=8,
        status="active",
    ),
    AssessmentInstrumentType(
        id="inst-single-leg-hop",
        type=AssessmentType.SINGLE_LEG_HOP,
        name="Single-Leg Hop Test",
        description="Limb symmetry index comparison for single hop, triple hop, & crossover hop distance.",
        duration_estimate="10–12 mins",
        score_range="0–100% LSI",
        max_score=100.0,
        items_count=3,
        status="active",
    ),
    AssessmentInstrumentType(
        id="inst-ikdc",
        type=AssessmentType.IKDC,
        name="IKDC Subjective Knee Evaluation",
        description="Standardized questionnaire evaluating knee symptoms, function, and sports activities.",
        duration_estimate="8–10 mins",
        score_range="0–100 score",
        max_score=100.0,
        items_count=10,
        status="active",
    ),
    AssessmentInstrumentType(
        id="inst-y-balance",
        type=AssessmentType.Y_BALANCE,
        name="Y-Balance Lower Quarter Test",
        description="Dynamic neuromuscular control & anterior/posteromedial/posterolateral reach distance asymmetry.",
        duration_estimate="10–15 mins",
        score_range="Composite % (0–100)",
        max_score=100.0,
        items_count=3,
        status="active",
    ),
    AssessmentInstrumentType(
        id="inst-mmt",
        type=AssessmentType.MMT,
        name="Manual Muscle Testing (MMT)",
        description="Clinical grade assessment of knee flexors, extension strength & hip abductors.",
        duration_estimate="5–7 mins",
        score_range="Grade 0–5",
        max_score=5.0,
        items_count=3,
        status="active",
    ),
    AssessmentInstrumentType(
        id="inst-lefs",
        type=AssessmentType.LEFS,
        name="Lower Extremity Functional Scale (LEFS)",
        description="20-item patient-reported questionnaire evaluating functional limitations in daily activities.",
        duration_estimate="5–8 mins",
        score_range="0–80 points",
        max_score=80.0,
        items_count=20,
        status="active",
    ),
]


@router.get("/instrument-types", response_model=list[AssessmentInstrumentType])
async def get_instrument_types(
    current_user: dict = Depends(get_current_user),
):
    """
    Return all supported clinical assessment instrument types dynamically
    from the backend.
    """
    return SUPPORTED_INSTRUMENTS


@router.post(
    "/",
    response_model=AssessmentPublic,
    status_code=201,
    dependencies=[Depends(require_role("therapist"))],
)
async def create_assessment(
    body: AssessmentCreate,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(require_role("therapist")),
):
    service = AssessmentService(db)
    return await service.create_assessment(
        data=body.model_dump(),
        therapist_id=current_user["sub"],
    )


@router.get("/{assessment_id}", response_model=AssessmentPublic)
async def get_assessment(
    assessment_id: str,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AssessmentService(db)
    return await service.get_assessment(assessment_id)


@router.get("/athlete/{athlete_id}")
async def get_athlete_assessments(
    athlete_id: str,
    limit: int = 100,
    db: PostgresDB = Depends(get_database),
    current_user: dict = Depends(get_current_user),
):
    service = AssessmentService(db)
    results = await service.get_for_athlete(athlete_id, limit=limit)
    return {"data": results, "count": len(results)}
