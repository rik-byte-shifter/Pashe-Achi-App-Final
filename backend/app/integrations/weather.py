from typing import Any

import httpx

from app.config import get_settings


class WeatherClient:
    """Backend-only adapters for Open-Meteo (free, no key) and OpenWeatherMap."""

    def __init__(self, client: httpx.AsyncClient | None = None) -> None:
        self._client = client

    async def fetch_open_meteo(self, lat: float, lng: float, hours: int = 12) -> dict[str, Any]:
        params = {
            "latitude": f"{lat:.4f}",
            "longitude": f"{lng:.4f}",
            "hourly": "precipitation,relative_humidity_2m,temperature_2m,windgusts_10m,weathercode",
            "forecast_hours": str(hours),
            "timezone": "Asia/Dhaka",
        }
        url = "https://api.open-meteo.com/v1/forecast"
        if self._client is not None:
            resp = await self._client.get(url, params=params, timeout=10.0)
        else:
            async with httpx.AsyncClient(timeout=10.0) as c:
                resp = await c.get(url, params=params)
        resp.raise_for_status()
        return resp.json()

    async def fetch_openweather_current(self, lat: float, lng: float) -> dict[str, Any] | None:
        key = get_settings().openweather_api_key.strip()
        if not key:
            return None
        params = {"lat": lat, "lon": lng, "appid": key, "units": "metric"}
        url = "https://api.openweathermap.org/data/2.5/weather"
        if self._client is not None:
            resp = await self._client.get(url, params=params, timeout=10.0)
        else:
            async with httpx.AsyncClient(timeout=10.0) as c:
                resp = await c.get(url, params=params)
        resp.raise_for_status()
        return resp.json()


class OpenRouteServiceClient:
    """Backend-only OpenRouteService adapter keeping ORS_KEY off the mobile client."""

    def __init__(self, client: httpx.AsyncClient | None = None) -> None:
        self._client = client

    async def foot_walking_route(
        self,
        *,
        from_lat: float,
        from_lng: float,
        to_lat: float,
        to_lng: float,
        avoid_rings: list[list[list[float]]] | None = None,
    ) -> dict[str, Any]:
        key = get_settings().ors_key.strip()
        if not key:
            raise RuntimeError("ORS_KEY not configured on backend")
        body: dict[str, Any] = {
            "coordinates": [[from_lng, from_lat], [to_lng, to_lat]],
            "instructions": False,
        }
        if avoid_rings:
            body["options"] = {
                "avoid_polygons": {
                    "type": "MultiPolygon",
                    "coordinates": [[ring] for ring in avoid_rings],
                }
            }
        url = "https://api.openrouteservice.org/v2/directions/foot-walking/geojson"
        headers = {"Authorization": key, "Content-Type": "application/json"}
        if self._client is not None:
            resp = await self._client.post(url, json=body, headers=headers, timeout=15.0)
        else:
            async with httpx.AsyncClient(timeout=15.0) as c:
                resp = await c.post(url, json=body, headers=headers)
        resp.raise_for_status()
        return resp.json()
