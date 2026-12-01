import uuid
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import delete, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import AuthenticatedUser, require_authenticated
from app.core.security import normalize_phone_hash
from app.db.models import (
    BlockedUser,
    NotificationJob,
    TrustedCircle,
    TrustedCircleMember,
    User,
    UserConnection,
    UserPreference,
)
from app.db.session import get_db
from app.schemas.auth import MessageResponse
from app.websocket.manager import ws_manager

router = APIRouter(prefix="/connections", tags=["connections"])


class ConnectionRequestPayload(BaseModel):
    target_user_id: uuid.UUID | None = None
    identifier: str | None = Field(default=None, min_length=2, max_length=255)


async def _is_blocked(db: AsyncSession, a: uuid.UUID, b: uuid.UUID) -> bool:
    row = await db.scalar(
        select(BlockedUser).where(
            or_(
                (BlockedUser.blocker_id == a) & (BlockedUser.blocked_id == b),
                (BlockedUser.blocker_id == b) & (BlockedUser.blocked_id == a),
            )
        )
    )
    return row is not None


@router.get("")
async def list_connections(
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, list[dict[str, Any]]]:
    me = current.user.id
    rows = (
        await db.scalars(
            select(UserConnection).where(
                or_(UserConnection.requester_id == me, UserConnection.addressee_id == me)
            )
        )
    ).all()

    peer_ids = {r.addressee_id if r.requester_id == me else r.requester_id for r in rows}
    user_map: dict[uuid.UUID, User] = {}
    pref_map: dict[uuid.UUID, UserPreference] = {}
    if peer_ids:
        users = (
            await db.scalars(select(User).where(User.id.in_(peer_ids), User.account_status == "active"))
        ).all()
        user_map = {u.id: u for u in users}
        prefs = (
            await db.scalars(select(UserPreference).where(UserPreference.user_id.in_(peer_ids)))
        ).all()
        pref_map = {p.user_id: p for p in prefs}

    # Circles I own
    my_circle_ids = list(
        (await db.scalars(select(TrustedCircle.id).where(TrustedCircle.owner_id == me))).all()
    )
    in_my_circle: set[uuid.UUID] = set()
    if my_circle_ids:
        in_my_circle = set(
            (
                await db.scalars(
                    select(TrustedCircleMember.user_id).where(
                        TrustedCircleMember.circle_id.in_(my_circle_ids),
                        TrustedCircleMember.invitation_status == "accepted",
                    )
                )
            ).all()
        )

    # Circles owned by peers where I am a member
    peer_circles = (
        await db.scalars(
            select(TrustedCircle.owner_id)
            .join(TrustedCircleMember, TrustedCircleMember.circle_id == TrustedCircle.id)
            .where(
                TrustedCircleMember.user_id == me,
                TrustedCircleMember.invitation_status == "accepted",
            )
        )
    ).all()
    i_am_in_their_circle = set(peer_circles)

    connections: list[dict[str, Any]] = []
    incoming: list[dict[str, Any]] = []
    outgoing: list[dict[str, Any]] = []

    for r in rows:
        peer_id = r.addressee_id if r.requester_id == me else r.requester_id
        peer = user_map.get(peer_id)
        if peer is None:
            continue
        pref = pref_map.get(peer_id)
        presence = (pref.notification_preferences or {}).get("_presence", {}) if pref else {}

        if r.status == "accepted":
            connections.append(
                {
                    "connection_id": str(r.id),
                    "user_id": str(peer.id),
                    "display_name": peer.display_name,
                    "email": peer.email,
                    "phone_number": peer.phone,
                    "photo_url": peer.profile_image,
                    "is_online": bool(presence.get("is_online", False)),
                    "last_seen_at": presence.get("updated_at"),
                    "in_my_close_circle": peer.id in in_my_circle,
                    "i_am_in_their_close_circle": peer.id in i_am_in_their_circle,
                    "created_at": r.created_at.isoformat(),
                }
            )
        elif r.status == "pending":
            item = {
                "connection_id": str(r.id),
                "user_id": str(peer.id),
                "display_name": peer.display_name,
                "email": peer.email,
                "photo_url": peer.profile_image,
                "created_at": r.created_at.isoformat(),
            }
            if r.addressee_id == me:
                incoming.append(item)
            else:
                outgoing.append(item)

    connections.sort(key=lambda c: (not c["in_my_close_circle"], c["display_name"].lower()))
    return {
        "connections": connections,
        "incoming_requests": incoming,
        "outgoing_requests": outgoing,
    }


@router.post("/request", status_code=status.HTTP_201_CREATED)
async def send_connection_request(
    payload: ConnectionRequestPayload,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    me = current.user.id
    target: User | None = None
    if payload.target_user_id is not None:
        target = await db.get(User, payload.target_user_id)
    elif payload.identifier:
        ident = payload.identifier.strip()
        ident_lower = ident.lower()
        phone_h = normalize_phone_hash(ident)
        filters = [User.email == ident_lower, User.phone == ident]
        if phone_h:
            filters.append(User.phone_hash == phone_h)
        target = await db.scalar(
            select(User).where(User.account_status == "active", or_(*filters))
        )
    else:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Provide target_user_id or identifier",
        )

    if target is None or target.account_status != "active":
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    if target.id == me:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot connect with yourself")
    if await _is_blocked(db, me, target.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="User is blocked")

    existing = await db.scalar(
        select(UserConnection).where(
            or_(
                (UserConnection.requester_id == me) & (UserConnection.addressee_id == target.id),
                (UserConnection.requester_id == target.id) & (UserConnection.addressee_id == me),
            )
        )
    )

    if existing is not None:
        if existing.status == "accepted":
            return {"connection_id": str(existing.id), "status": "accepted"}
        if existing.status == "pending":
            if existing.addressee_id == me:
                # Peer already requested me -> auto-accept!
                existing.status = "accepted"
                notif_payload = {
                    "title": "Connection accepted",
                    "body": f"{current.user.display_name} accepted your connection request.",
                    "data": {
                        "type": "connection_accepted",
                        "user_id": str(me),
                        "display_name": current.user.display_name,
                    },
                    "seen": False,
                }
                db.add(
                    NotificationJob(
                        user_id=target.id,
                        notification_type="connection_accepted",
                        payload=notif_payload,
                        status="pending",
                    )
                )
                await db.commit()
                await ws_manager.broadcast(
                    channel=f"user:{target.id}",
                    event_type="connection_accepted",
                    resource_id=str(existing.id),
                    data=notif_payload,
                )
                return {"connection_id": str(existing.id), "status": "accepted"}
            return {"connection_id": str(existing.id), "status": "pending"}
        # Was declined -> reset to pending from current user
        existing.requester_id = me
        existing.addressee_id = target.id
        existing.status = "pending"
        conn = existing
    else:
        conn = UserConnection(requester_id=me, addressee_id=target.id, status="pending")
        db.add(conn)
        await db.flush()

    notif_payload = {
        "title": "New connection request",
        "body": f"{current.user.display_name} wants to connect with you on Pashe Achi.",
        "data": {
            "type": "connection_request",
            "connection_id": str(conn.id),
            "requester_id": str(me),
            "display_name": current.user.display_name,
        },
        "seen": False,
    }
    db.add(
        NotificationJob(
            user_id=target.id,
            notification_type="connection_request",
            payload=notif_payload,
            status="pending",
        )
    )
    await db.commit()
    await ws_manager.broadcast(
        channel=f"user:{target.id}",
        event_type="connection_request",
        resource_id=str(conn.id),
        data=notif_payload,
    )
    return {"connection_id": str(conn.id), "status": "pending"}


@router.post("/{connection_id}/accept")
async def accept_connection(
    connection_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    conn = await db.get(UserConnection, connection_id)
    if conn is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Connection request not found")
    if conn.addressee_id != current.user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to accept this request")
    if conn.status == "accepted":
        return {"connection_id": str(conn.id), "status": "accepted"}

    conn.status = "accepted"
    notif_payload = {
        "title": "Connection accepted",
        "body": f"{current.user.display_name} accepted your connection request.",
        "data": {
            "type": "connection_accepted",
            "user_id": str(current.user.id),
            "display_name": current.user.display_name,
        },
        "seen": False,
    }
    db.add(
        NotificationJob(
            user_id=conn.requester_id,
            notification_type="connection_accepted",
            payload=notif_payload,
            status="pending",
        )
    )
    await db.commit()
    await ws_manager.broadcast(
        channel=f"user:{conn.requester_id}",
        event_type="connection_accepted",
        resource_id=str(conn.id),
        data=notif_payload,
    )
    return {"connection_id": str(conn.id), "status": "accepted"}


@router.post("/{connection_id}/decline", response_model=MessageResponse)
async def decline_connection(
    connection_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    conn = await db.get(UserConnection, connection_id)
    if conn is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Connection request not found")
    if current.user.id not in (conn.requester_id, conn.addressee_id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized")
    await db.delete(conn)
    await db.commit()
    return MessageResponse(message="Connection request removed")


@router.delete("/{peer_user_id}", response_model=MessageResponse)
async def remove_connection(
    peer_user_id: uuid.UUID,
    current: AuthenticatedUser = Depends(require_authenticated),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    me = current.user.id
    await db.execute(
        delete(UserConnection).where(
            or_(
                (UserConnection.requester_id == me) & (UserConnection.addressee_id == peer_user_id),
                (UserConnection.requester_id == peer_user_id) & (UserConnection.addressee_id == me),
            )
        )
    )
    # Also remove from each other's Close Circles
    my_circles = list((await db.scalars(select(TrustedCircle.id).where(TrustedCircle.owner_id == me))).all())
    if my_circles:
        await db.execute(
            delete(TrustedCircleMember).where(
                TrustedCircleMember.circle_id.in_(my_circles),
                TrustedCircleMember.user_id == peer_user_id,
            )
        )
    peer_circles = list(
        (await db.scalars(select(TrustedCircle.id).where(TrustedCircle.owner_id == peer_user_id))).all()
    )
    if peer_circles:
        await db.execute(
            delete(TrustedCircleMember).where(
                TrustedCircleMember.circle_id.in_(peer_circles),
                TrustedCircleMember.user_id == me,
            )
        )
    await db.commit()
    return MessageResponse(message="Connection removed")
