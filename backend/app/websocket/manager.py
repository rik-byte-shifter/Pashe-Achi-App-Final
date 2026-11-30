import uuid
from collections import defaultdict
from datetime import datetime, timezone
from typing import Any

from fastapi import WebSocket


class ConnectionManager:
    """Manages authenticated WebSocket connections and channel subscriptions."""

    def __init__(self) -> None:
        self._channels: dict[str, set[WebSocket]] = defaultdict(set)
        self._socket_channels: dict[WebSocket, set[str]] = defaultdict(set)

    def subscribe(self, websocket: WebSocket, channel: str) -> None:
        self._channels[channel].add(websocket)
        self._socket_channels[websocket].add(channel)

    def unsubscribe(self, websocket: WebSocket, channel: str) -> None:
        self._channels[channel].discard(websocket)
        self._socket_channels[websocket].discard(channel)

    def disconnect(self, websocket: WebSocket) -> None:
        for channel in list(self._socket_channels.get(websocket, set())):
            self._channels[channel].discard(websocket)
        self._socket_channels.pop(websocket, None)

    async def broadcast(
        self,
        *,
        channel: str,
        event_type: str,
        resource_id: str,
        data: dict[str, Any],
    ) -> None:
        envelope = {
            "event_id": str(uuid.uuid4()),
            "event_type": event_type,
            "resource_id": resource_id,
            "occurred_at": datetime.now(timezone.utc).isoformat(),
            "data": data,
        }
        dead: list[WebSocket] = []
        for ws in list(self._channels.get(channel, set())):
            try:
                await ws.send_json(envelope)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(ws)


ws_manager = ConnectionManager()
