from fastapi import APIRouter, Depends, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_admin, require_authenticated
from app.db.models import ModelEvaluation
from app.db.session import get_db
from app.schemas.hazards_ai import (
    AssistantChatRequest,
    AssistantChatResponse,
    AssistantToolRequest,
    ModelEvaluationCreateRequest,
    ModelEvaluationResponse,
)
from app.services.assistant_service import AssistantService

router = APIRouter(tags=["assistant"])


@router.post("/assistant/chat", response_model=AssistantChatResponse)
async def assistant_chat(
    payload: AssistantChatRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> AssistantChatResponse:
    return await AssistantService(db).chat(user_id=current.user.id, payload=payload)


@router.post("/assistant/tools")
async def assistant_tool(
    payload: AssistantToolRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict:
    return await AssistantService(db).run_tool(
        user_id=current.user.id,
        tool_name=payload.tool_name,
        arguments=payload.arguments,
    )


@router.post(
    "/ml/evaluations",
    response_model=ModelEvaluationResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_model_evaluation(
    payload: ModelEvaluationCreateRequest,
    current: AuthenticatedUser = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
) -> ModelEvaluationResponse:
    row = ModelEvaluation(
        model_name=payload.model_name,
        model_version=payload.model_version,
        dataset=payload.dataset,
        metric_name=payload.metric_name,
        metric_value=payload.metric_value,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return ModelEvaluationResponse(
        id=row.id,
        model_name=row.model_name,
        model_version=row.model_version,
        dataset=row.dataset,
        metric_name=row.metric_name,
        metric_value=row.metric_value,
        evaluated_at=row.evaluated_at,
    )


@router.get("/ml/evaluations", response_model=list[ModelEvaluationResponse])
async def list_model_evaluations(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[ModelEvaluationResponse]:
    rows = (
        await db.scalars(
            select(ModelEvaluation).order_by(ModelEvaluation.evaluated_at.desc()).limit(50)
        )
    ).all()
    return [
        ModelEvaluationResponse(
            id=r.id,
            model_name=r.model_name,
            model_version=r.model_version,
            dataset=r.dataset,
            metric_name=r.metric_name,
            metric_value=r.metric_value,
            evaluated_at=r.evaluated_at,
        )
        for r in rows
    ]
