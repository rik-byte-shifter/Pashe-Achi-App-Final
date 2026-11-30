import uuid
import jwt
from fastapi import Depends, FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect, status
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.router import api_router
from app.config import get_settings
from app.core.security import decode_access_token
from app.db.models import UserRole, UserSession
from app.db.session import check_db_health, get_db
from app.services.chat_service import ChatService
from app.services.sos_service import SosService
from app.websocket.manager import ws_manager

settings = get_settings()

app = FastAPI(
    title=settings.app_name,
    version="2.0.0-alpha",
    docs_url="/docs",
    redoc_url="/redoc",
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:5173", "http://127.0.0.1:5173"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.include_router(api_router, prefix=settings.api_v1_prefix)


@app.get("/health", tags=["health"])
async def health() -> dict[str, str]:
    return {"status": "ok", "service": settings.app_name}


@app.get("/health/db", tags=["health"])
async def health_db() -> dict:
    try:
        result = await check_db_health()
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Database health check failed: {exc}",
        ) from exc
    if result.get("status") != "ok":
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=result,
        )
    return result


@app.websocket("/ws")
async def websocket_endpoint(
    websocket: WebSocket,
    token: str = Query(...),
    db: AsyncSession = Depends(get_db),
) -> None:
    try:
        payload = decode_access_token(token)
        user_id = uuid.UUID(payload["sub"])
        session_id = uuid.UUID(payload["sid"])
    except (jwt.PyJWTError, KeyError, ValueError):
        await websocket.close(code=4401)
        return

    session_row = await db.get(UserSession, session_id)
    if session_row is None or session_row.user_id != user_id or session_row.revoked_at is not None:
        await websocket.close(code=4401)
        return

    roles = list((await db.scalars(select(UserRole.role).where(UserRole.user_id == user_id))).all()) or ["user"]
    await websocket.accept()
    try:
        while True:
            msg = await websocket.receive_json()
            action = msg.get("action")
            channel = str(msg.get("channel") or "")
            if action == "subscribe" and channel.startswith("sos:"):
                try:
                    sos_id = uuid.UUID(channel.split(":", 1)[1])
                except ValueError:
                    await websocket.send_json({"error": "invalid_channel"})
                    continue
                allowed = await SosService(db).can_access_sos(
                    sos_id=sos_id,
                    user_id=user_id,
                    roles=roles,
                )
                if not allowed:
                    await websocket.send_json({"error": "forbidden", "channel": channel})
                    continue
                ws_manager.subscribe(websocket, channel)
                await websocket.send_json({"subscribed": channel})
            elif action == "subscribe" and channel.startswith("chat:"):
                try:
                    conv_id = uuid.UUID(channel.split(":", 1)[1])
                except ValueError:
                    await websocket.send_json({"error": "invalid_channel"})
                    continue
                allowed = await ChatService(db).can_access_conversation(
                    conversation_id=conv_id,
                    user_id=user_id,
                )
                if not allowed:
                    await websocket.send_json({"error": "forbidden", "channel": channel})
                    continue
                ws_manager.subscribe(websocket, channel)
                await websocket.send_json({"subscribed": channel})
            elif action == "subscribe" and channel == "alerts:global":
                ws_manager.subscribe(websocket, channel)
                await websocket.send_json({"subscribed": channel})
            elif action == "subscribe" and channel == "sos:live":
                if "admin" not in roles and "moderator" not in roles:
                    await websocket.send_json({"error": "forbidden", "channel": channel})
                    continue
                ws_manager.subscribe(websocket, channel)
                await websocket.send_json({"subscribed": channel})
            elif action == "unsubscribe" and channel:
                ws_manager.unsubscribe(websocket, channel)
    except WebSocketDisconnect:
        ws_manager.disconnect(websocket)
