from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.db.models import UserReport
from app.db.session import get_db

router = APIRouter(prefix="/reports", tags=["reports"])


class ReportCreateRequest(BaseModel):
    title: str = Field(min_length=1, max_length=160)
    description: str = Field(min_length=1, max_length=2000)
    category: str = Field(default="General feedback", max_length=60)
    location_name: str | None = Field(default=None, max_length=160)


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_report(
    payload: ReportCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    row = UserReport(
        user_id=current.user.id,
        user_name=current.user.display_name or "User",
        title=payload.title.strip(),
        description=payload.description.strip(),
        category=payload.category.strip() or "General feedback",
        location_name=payload.location_name.strip() if payload.location_name else None,
        status="pending",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": str(row.id),
        "user_id": str(row.user_id),
        "user_name": row.user_name,
        "title": row.title,
        "description": row.description,
        "category": row.category,
        "location_name": row.location_name,
        "status": row.status,
        "created_at": row.created_at.isoformat(),
    }


@router.get("")
async def list_reports(
    limit: int = Query(default=50, ge=1, le=100),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = (
        await db.scalars(
            select(UserReport)
            .order_by(UserReport.created_at.desc())
            .limit(limit)
        )
    ).all()
    return [
        {
            "id": str(r.id),
            "user_id": str(r.user_id),
            "user_name": r.user_name,
            "title": r.title,
            "description": r.description,
            "category": r.category,
            "location_name": r.location_name,
            "status": r.status,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows
    ]
