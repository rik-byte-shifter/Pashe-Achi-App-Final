import uuid
from typing import Optional

from fastapi import HTTPException, status
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models import (
    BlockedUser,
    Conversation,
    ConversationMember,
    Message,
    MessageAttachment,
    User,
)
from app.schemas.chat import (
    ConversationResponse,
    MessageAttachmentRequest,
    MessageCreateRequest,
    MessageResponse,
)
from app.websocket.manager import ws_manager


class ChatService:
    """1-on-1 conversations, membership checks, REST+WS block enforcement, and pagination."""

    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def is_blocked_between(self, user_a: uuid.UUID, user_b: uuid.UUID) -> bool:
        row = await self.db.scalar(
            select(BlockedUser).where(
                or_(
                    (BlockedUser.blocker_id == user_a) & (BlockedUser.blocked_id == user_b),
                    (BlockedUser.blocker_id == user_b) & (BlockedUser.blocked_id == user_a),
                )
            )
        )
        return row is not None

    async def can_access_conversation(self, *, conversation_id: uuid.UUID, user_id: uuid.UUID) -> bool:
        member = await self.db.scalar(
            select(ConversationMember).where(
                ConversationMember.conversation_id == conversation_id,
                ConversationMember.user_id == user_id,
            )
        )
        if member is None:
            return False
        members = (
            await self.db.scalars(
                select(ConversationMember.user_id).where(
                    ConversationMember.conversation_id == conversation_id
                )
            )
        ).all()
        for other_id in members:
            if other_id != user_id and await self.is_blocked_between(user_id, other_id):
                return False
        return True

    async def _build_conversation_response(
        self,
        conv: Conversation,
        members: list[uuid.UUID],
    ) -> ConversationResponse:
        users = (
            await self.db.scalars(select(User).where(User.id.in_(members)))
        ).all() if members else []
        participant_names = {str(u.id): u.display_name for u in users}
        participant_photos = {
            str(u.id): u.profile_image for u in users if u.profile_image
        }
        last_msg = await self.db.scalar(
            select(Message)
            .where(Message.conversation_id == conv.id, Message.deleted_at.is_(None))
            .order_by(Message.created_at.desc())
            .limit(1)
        )
        last_preview = None
        if last_msg is not None:
            last_preview = "📷 Photo" if last_msg.message_type == "image" else last_msg.ciphertext
        return ConversationResponse(
            id=conv.id,
            conversation_type=conv.conversation_type,
            member_ids=members,
            participants=members,
            participant_names=participant_names,
            participant_photos=participant_photos,
            last_message=last_preview,
            last_message_sender_id=last_msg.sender_id if last_msg else None,
            last_message_at=last_msg.created_at if last_msg else conv.created_at,
            created_at=conv.created_at,
        )

    async def create_or_get_direct(
        self,
        *,
        user_id: uuid.UUID,
        peer_user_id: uuid.UUID,
    ) -> ConversationResponse:
        if user_id == peer_user_id:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot chat with yourself")
        peer = await self.db.get(User, peer_user_id)
        if peer is None or peer.account_status != "active":
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Peer user not found")
        if await self.is_blocked_between(user_id, peer_user_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Messaging is blocked between users")

        # Check existing direct conversation
        my_convs = (
            await self.db.scalars(
                select(ConversationMember.conversation_id).where(
                    ConversationMember.user_id == user_id
                )
            )
        ).all()
        for conv_id in my_convs:
            members = list(
                (
                    await self.db.scalars(
                        select(ConversationMember.user_id).where(
                            ConversationMember.conversation_id == conv_id
                        )
                    )
                ).all()
            )
            if set(members) == {user_id, peer_user_id}:
                conv = await self.db.get(Conversation, conv_id)
                return await self._build_conversation_response(conv, members)

        conv = Conversation(conversation_type="direct")
        self.db.add(conv)
        await self.db.flush()
        self.db.add_all([
            ConversationMember(conversation_id=conv.id, user_id=user_id),
            ConversationMember(conversation_id=conv.id, user_id=peer_user_id),
        ])
        await self.db.commit()
        await self.db.refresh(conv)
        return await self._build_conversation_response(conv, [user_id, peer_user_id])

    async def list_conversations(self, user_id: uuid.UUID) -> list[ConversationResponse]:
        conv_ids = (
            await self.db.scalars(
                select(ConversationMember.conversation_id).where(
                    ConversationMember.user_id == user_id
                )
            )
        ).all()
        out: list[ConversationResponse] = []
        for conv_id in conv_ids:
            conv = await self.db.get(Conversation, conv_id)
            if conv is None:
                continue
            members = list(
                (
                    await self.db.scalars(
                        select(ConversationMember.user_id).where(
                            ConversationMember.conversation_id == conv_id
                        )
                    )
                ).all()
            )
            out.append(await self._build_conversation_response(conv, members))
        out.sort(key=lambda c: c.last_message_at or c.created_at, reverse=True)
        return out

    async def list_messages(
        self,
        *,
        conversation_id: uuid.UUID,
        user_id: uuid.UUID,
        limit: int,
        offset: int,
    ) -> list[MessageResponse]:
        if not await self.can_access_conversation(conversation_id=conversation_id, user_id=user_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized for this conversation")
        rows = (
            await self.db.scalars(
                select(Message)
                .where(Message.conversation_id == conversation_id, Message.deleted_at.is_(None))
                .order_by(Message.created_at.desc())
                .offset(offset)
                .limit(limit)
            )
        ).all()
        return [
            MessageResponse(
                id=m.id,
                conversation_id=m.conversation_id,
                sender_id=m.sender_id,
                message_type=m.message_type,
                ciphertext=m.ciphertext,
                created_at=m.created_at,
            )
            for m in rows
        ]

    async def send_message(
        self,
        *,
        conversation_id: uuid.UUID,
        user_id: uuid.UUID,
        payload: MessageCreateRequest,
    ) -> MessageResponse:
        if not await self.can_access_conversation(conversation_id=conversation_id, user_id=user_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Blocked or not a conversation member")
        msg = Message(
            conversation_id=conversation_id,
            sender_id=user_id,
            message_type=payload.message_type,
            ciphertext=payload.ciphertext,
        )
        self.db.add(msg)
        await self.db.commit()
        await self.db.refresh(msg)
        resp = MessageResponse(
            id=msg.id,
            conversation_id=msg.conversation_id,
            sender_id=msg.sender_id,
            message_type=msg.message_type,
            ciphertext=msg.ciphertext,
            created_at=msg.created_at,
        )
        payload_dict = resp.model_dump(mode="json")
        await ws_manager.broadcast(
            channel=f"chat:{conversation_id}",
            event_type="chat.message.created",
            resource_id=str(conversation_id),
            data=payload_dict,
        )
        member_ids = (
            await self.db.scalars(
                select(ConversationMember.user_id).where(
                    ConversationMember.conversation_id == conversation_id
                )
            )
        ).all()
        for member_id in member_ids:
            await ws_manager.broadcast(
                channel=f"user:{member_id}",
                event_type="chat.message.created",
                resource_id=str(conversation_id),
                data=payload_dict,
            )
        return resp

    async def add_attachment(
        self,
        *,
        conversation_id: uuid.UUID,
        user_id: uuid.UUID,
        payload: MessageAttachmentRequest,
    ) -> None:
        if not await self.can_access_conversation(conversation_id=conversation_id, user_id=user_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized")
        msg = await self.db.get(Message, payload.message_id)
        if msg is None or msg.conversation_id != conversation_id or msg.sender_id != user_id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Message not found")
        self.db.add(
            MessageAttachment(
                message_id=msg.id,
                cloudinary_public_id=payload.cloudinary_public_id,
                media_url=payload.media_url,
            )
        )
        await self.db.commit()

    async def block_user(self, *, blocker_id: uuid.UUID, blocked_id: uuid.UUID) -> None:
        if blocker_id == blocked_id:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot block yourself")
        existing = await self.db.scalar(
            select(BlockedUser).where(
                BlockedUser.blocker_id == blocker_id,
                BlockedUser.blocked_id == blocked_id,
            )
        )
        if existing is None:
            self.db.add(BlockedUser(blocker_id=blocker_id, blocked_id=blocked_id))
            await self.db.commit()

    async def unblock_user(self, *, blocker_id: uuid.UUID, blocked_id: uuid.UUID) -> None:
        existing = await self.db.scalar(
            select(BlockedUser).where(
                BlockedUser.blocker_id == blocker_id,
                BlockedUser.blocked_id == blocked_id,
            )
        )
        if existing is not None:
            await self.db.delete(existing)
            await self.db.commit()
