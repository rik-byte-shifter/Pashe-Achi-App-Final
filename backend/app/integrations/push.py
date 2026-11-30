from dataclasses import dataclass
from typing import Any, Protocol

import httpx


@dataclass
class PushDispatchResult:
    accepted: bool
    channel: str
    error: str | None = None


class PushProvider(Protocol):
    async def send(
        self,
        *,
        user_id: str,
        endpoint: str | None,
        payload: dict[str, Any],
    ) -> PushDispatchResult: ...


class UnifiedPushProvider:
    """Dispatches notifications to a user's UnifiedPush distributor endpoint.

    Note: UnifiedPush requires a compatible distributor installed on the Android device.
    `accepted=True` indicates the distributor endpoint accepted the HTTP POST, NOT that a human read it.
    """

    def __init__(self, http_client: httpx.AsyncClient | None = None) -> None:
        self._client = http_client

    async def send(
        self,
        *,
        user_id: str,
        endpoint: str | None,
        payload: dict[str, Any],
    ) -> PushDispatchResult:
        if not endpoint:
            return PushDispatchResult(
                accepted=False,
                channel="unifiedpush",
                error="No UnifiedPush endpoint registered for device",
            )
        try:
            if self._client is not None:
                resp = await self._client.post(endpoint, json=payload, timeout=10.0)
            else:
                async with httpx.AsyncClient(timeout=10.0) as client:
                    resp = await client.post(endpoint, json=payload)
            if 200 <= resp.status_code < 300:
                return PushDispatchResult(accepted=True, channel="unifiedpush")
            return PushDispatchResult(
                accepted=False,
                channel="unifiedpush",
                error=f"Distributor returned HTTP {resp.status_code}",
            )
        except Exception as exc:
            return PushDispatchResult(
                accepted=False,
                channel="unifiedpush",
                error=str(exc),
            )
