import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.schemas.chat import (
    ConversationCreateRequest,
    ConversationResponse,
    MessageAttachmentRequest,
    MessageCreateRequest,
    MessageResponse as ChatMessageResponse,
)
from app.services.chat_service import ChatService

router = APIRouter(tags=["chat"])


@router.post("/chats", response_model=ConversationResponse, status_code=status.HTTP_201_CREATED)
async def create_chat(
    payload: ConversationCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> ConversationResponse:
    return await ChatService(db).create_or_get_direct(
        user_id=current.user.id,
        peer_user_id=payload.peer_user_id,
    )


@router.get("/chats", response_model=list[ConversationResponse])
async def list_chats(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[ConversationResponse]:
    return await ChatService(db).list_conversations(current.user.id)


@router.get("/chats/{chat_id}/messages", response_model=list[ChatMessageResponse])
async def list_messages(
    chat_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> list[ChatMessageResponse]:
    return await ChatService(db).list_messages(
        conversation_id=chat_id,
        user_id=current.user.id,
        limit=limit,
        offset=offset,
    )


@router.post("/chats/{chat_id}/messages", response_model=ChatMessageResponse, status_code=status.HTTP_201_CREATED)
async def send_message(
    chat_id: uuid.UUID,
    payload: MessageCreateRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> ChatMessageResponse:
    return await ChatService(db).send_message(
        conversation_id=chat_id,
        user_id=current.user.id,
        payload=payload,
    )


@router.post("/chats/{chat_id}/read", response_model=MessageResponse)
async def mark_chat_read(
    chat_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await ChatService(db).list_messages(conversation_id=chat_id, user_id=current.user.id, limit=1, offset=0)
    return MessageResponse(message="Marked as read")


@router.post("/chats/{chat_id}/attachments", response_model=MessageResponse, status_code=status.HTTP_201_CREATED)
async def add_attachment(
    chat_id: uuid.UUID,
    payload: MessageAttachmentRequest,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await ChatService(db).add_attachment(
        conversation_id=chat_id,
        user_id=current.user.id,
        payload=payload,
    )
    return MessageResponse(message="Attachment recorded")


@router.post("/users/{user_id}/block", response_model=MessageResponse)
async def block_user(
    user_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await ChatService(db).block_user(blocker_id=current.user.id, blocked_id=user_id)
    return MessageResponse(message="User blocked")


@router.delete("/users/{user_id}/block", response_model=MessageResponse)
async def unblock_user(
    user_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await ChatService(db).unblock_user(blocker_id=current.user.id, blocked_id=user_id)
    return MessageResponse(message="User unblocked")
