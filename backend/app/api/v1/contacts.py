import hashlib
import re
import uuid

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.core.security import decrypt_sensitive, encrypt_sensitive
from app.db.models import EmergencyContact
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.schemas.chat import (
    ContactCreateRequest,
    ContactResponse,
    ContactUpdateRequest,
)

router = APIRouter(prefix="/contacts", tags=["contacts"])


def _phone_hash(phone: str) -> str:
    digits = re.sub(r"\D", "", phone)
    return hashlib.sha256(digits.encode("utf-8")).hexdigest()


def _to_response(row: EmergencyContact) -> ContactResponse:
    return ContactResponse(
        id=row.id,
        contact_name=row.contact_name,
        phone_number=decrypt_sensitive(row.phone_encrypted),
        relationship=row.relationship,
        priority=row.priority,
        created_at=row.created_at,
    )


@router.get("", response_model=list[ContactResponse])
async def list_contacts(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[ContactResponse]:
    rows = (
        await db.scalars(
            select(EmergencyContact)
            .where(EmergencyContact.user_id == current.user.id)
            .order_by(EmergencyContact.priority.asc(), EmergencyContact.created_at.asc())
        )
    ).all()
    return [_to_response(r) for r in rows]


@router.post("", response_model=ContactResponse, status_code=status.HTTP_201_CREATED)
async def create_contact(
    payload: ContactCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> ContactResponse:
    row = EmergencyContact(
        user_id=current.user.id,
        contact_name=payload.contact_name.strip(),
        phone_encrypted=encrypt_sensitive(payload.phone_number.strip()),
        phone_hash=_phone_hash(payload.phone_number),
        relationship=payload.relationship,
        priority=payload.priority,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _to_response(row)


@router.patch("/{contact_id}", response_model=ContactResponse)
async def update_contact(
    contact_id: uuid.UUID,
    payload: ContactUpdateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> ContactResponse:
    row = await db.get(EmergencyContact, contact_id)
    if row is None or row.user_id != current.user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Contact not found")
    if payload.contact_name is not None:
        row.contact_name = payload.contact_name.strip()
    if payload.phone_number is not None:
        row.phone_encrypted = encrypt_sensitive(payload.phone_number.strip())
        row.phone_hash = _phone_hash(payload.phone_number)
    if payload.relationship is not None:
        row.relationship = payload.relationship
    if payload.priority is not None:
        row.priority = payload.priority
    await db.commit()
    return _to_response(row)


@router.delete("/{contact_id}", response_model=MessageResponse)
async def delete_contact(
    contact_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    row = await db.get(EmergencyContact, contact_id)
    if row is None or row.user_id != current.user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Contact not found")
    await db.delete(row)
    await db.commit()
    return MessageResponse(message="Contact deleted")
