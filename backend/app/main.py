import asyncio
import logging
import uuid
from contextlib import asynccontextmanager
from pathlib import Path

import httpx
import jwt
from fastapi import Depends, FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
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
logger = logging.getLogger("pashe_achi.main")
BACKEND_DIR = Path(__file__).resolve().parent.parent


async def _announce_public_url() -> None:
    """Publish the tunnel URL to a free ntfy.sh topic so installed apps can find this server."""
    url = settings.public_url.strip().rstrip("/")
    if not url or not settings.discovery_topic:
        return
    while True:
        try:
            async with httpx.AsyncClient(timeout=10) as client:
                await client.post(f"https://ntfy.sh/{settings.discovery_topic}", content=url)
            logger.info("Announced public URL %s", url)
        except Exception as exc:  # network hiccups must never crash the API
            logger.warning("Public URL announce failed: %s", exc)
        await asyncio.sleep(30 * 60)


@asynccontextmanager
async def lifespan(_: FastAPI):
    task = asyncio.create_task(_announce_public_url())
    try:
        yield
    finally:
        task.cancel()


app = FastAPI(
    title=settings.app_name,
    version="2.0.0-alpha",
    docs_url="/docs",
    redoc_url="/redoc",
    lifespan=lifespan,
)
# App clients authenticate with bearer tokens, so any origin may call the API.
app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r".*",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.include_router(api_router, prefix=settings.api_v1_prefix)


@app.get("/health", tags=["health"])
async def health() -> dict[str, str]:
    return {"status": "ok", "service": settings.app_name}


@app.get("/server-info", tags=["health"])
async def server_info() -> dict[str, str]:
    return {
        "public_url": settings.public_url,
        "api_base": f"{settings.public_url.rstrip('/')}{settings.api_v1_prefix}" if settings.public_url else "",
        "discovery_topic": settings.discovery_topic,
    }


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
    ws_manager.subscribe(websocket, f"user:{user_id}")
    try:
        while True:
            msg = await websocket.receive_json()
            action = msg.get("action")
            channel = str(msg.get("channel") or "")
            if action == "subscribe" and channel == f"user:{user_id}":
                ws_manager.subscribe(websocket, channel)
                await websocket.send_json({"subscribed": channel})
            elif action == "subscribe" and channel.startswith("sos:"):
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
            elif action == "ping":
                await websocket.send_json({"pong": True})
    except WebSocketDisconnect:
        ws_manager.disconnect(websocket)
    except Exception:
        ws_manager.disconnect(websocket)


def _resolve_dir(raw: str) -> Path:
    path = Path(raw)
    return path if path.is_absolute() else (BACKEND_DIR / path).resolve()


_share_page = _resolve_dir("../web_share/index.html")
if _share_page.exists():
    @app.get("/share/{token}", include_in_schema=False)
    async def _share_page_route(token: str) -> FileResponse:
        return FileResponse(_share_page, media_type="text/html")


_admin_dir = _resolve_dir(settings.admin_app_dir)
if (_admin_dir / "index.html").exists():
    @app.get("/admin", include_in_schema=False)
    async def _admin_redirect() -> RedirectResponse:
        return RedirectResponse(url="/admin/")

    app.mount("/admin", StaticFiles(directory=_admin_dir, html=True), name="admin")

# Mounted last so API, WebSocket, docs and health routes take precedence.
_web_dir = _resolve_dir(settings.web_app_dir)
if (_web_dir / "index.html").exists():
    app.mount("/", StaticFiles(directory=_web_dir, html=True), name="web")
