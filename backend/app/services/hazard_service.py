import math
from datetime import datetime, timezone
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models import DangerAlert, FloodCell, ResilienceScore, RiskCell
from app.integrations.weather import OpenRouteServiceClient, WeatherClient
from app.schemas.hazards_ai import (
    DivisionResilienceResponse,
    FacilityResponse,
    HazardComponentOut,
    HazardSnapshotResponse,
    SaferRouteRequest,
    SaferRouteResponse,
)
from app.services.geo_service import (
    circle_to_polygon,
    count_hazard_crossings,
    haversine_km,
    validate_wgs84,
)
from app.services.sos_service import _parse_wkt

BD_DIVISIONS: dict[str, tuple[float, float]] = {
    "dhaka": (23.8103, 90.4125),
    "rajshahi": (24.3745, 88.6042),
    "khulna": (22.8456, 89.5403),
    "chattogram": (22.3569, 91.7832),
    "sylhet": (24.8949, 91.8687),
    "barishal": (22.7010, 90.3535),
    "rangpur": (25.7439, 89.2752),
    "mymensingh": (24.7471, 90.4203),
}

# Verified baseline Bangladesh facilities (preserved from Flutter SafePlacesService)
BD_FACILITIES: list[dict[str, Any]] = [
    {"id": "fac-dmc", "name": "Dhaka Medical College Hospital", "kind": "hospital", "lat": 23.7258, "lng": 90.3976},
    {"id": "fac-ramna-ps", "name": "Ramna Model Police Station", "kind": "police", "lat": 23.7436, "lng": 90.4021},
    {"id": "fac-siddique-fs", "name": "Siddique Bazar Fire Station", "kind": "fire_station", "lat": 23.7247, "lng": 90.4083},
    {"id": "fac-lazz-pharma", "name": "Lazz Pharma Shahbag", "kind": "pharmacy", "lat": 23.7389, "lng": 90.3958},
    {"id": "fac-du-shelter", "name": "TSC Emergency Assembly Point", "kind": "shelter", "lat": 23.7327, "lng": 90.3955},
    {"id": "fac-viqarunnisa", "name": "Viqarunnisa Noon School", "kind": "school", "lat": 23.7443, "lng": 90.4098},
]


def heat_index_c(temp_c: float, rh: float) -> float:
    t_f = temp_c * 9.0 / 5.0 + 32.0
    if t_f < 80.0:
        return temp_c
    hi = (
        -42.379
        + 2.04901523 * t_f
        + 10.14333127 * rh
        - 0.22475541 * t_f * rh
        - 0.00683783 * t_f * t_f
        - 0.05481717 * rh * rh
        + 0.00122874 * t_f * t_f * rh
        + 0.00085282 * t_f * rh * rh
        - 0.00000199 * t_f * t_f * rh * rh
    )
    return (hi - 32.0) * 5.0 / 9.0


def _band(score: float) -> str:
    if score >= 80:
        return "Severe"
    if score >= 60:
        return "High"
    if score >= 35:
        return "Moderate"
    return "Low"


class HazardService:
    """Backend HazardAggregator, PostGIS/geospatial risk queries, and safer routing."""

    def __init__(
        self,
        db: AsyncSession,
        weather_client: WeatherClient | None = None,
        ors_client: OpenRouteServiceClient | None = None,
    ) -> None:
        self.db = db
        self.weather = weather_client or WeatherClient()
        self.ors = ors_client or OpenRouteServiceClient()

    async def current_hazards(self, *, lat: float, lng: float, crs: str = "EPSG:4326") -> HazardSnapshotResponse:
        validate_wgs84(lat, lng, crs)
        now = datetime.now(timezone.utc)

        rain_12h = 0.0
        temp_c = 30.0
        humidity = 72.0
        gust_kmh = 15.0
        weather_source = "fallback"

        try:
            meteo = await self.weather.fetch_open_meteo(lat, lng, hours=12)
            hourly = meteo.get("hourly") or {}
            precip = hourly.get("precipitation") or []
            rain_12h = sum(float(x or 0) for x in precip[:12])
            temps = hourly.get("temperature_2m") or []
            hums = hourly.get("relative_humidity_2m") or []
            gusts = hourly.get("windgusts_10m") or []
            if temps:
                temp_c = float(temps[0] or 30.0)
            if hums:
                humidity = float(hums[0] or 72.0)
            if gusts:
                gust_kmh = max(float(g or 0) for g in gusts[:8])
            weather_source = "open-meteo"
        except Exception:
            pass

        flood_score = min(100, int(rain_12h * 1.6))
        hi = heat_index_c(temp_c, humidity)
        heat_score = 85 if hi >= 41 else 65 if hi >= 35 else 40 if hi >= 30 else 15
        storm_score = 75 if gust_kmh >= 60 else 45 if gust_kmh >= 40 else 12

        # Include community risk/waterlogging alerts within 5 km
        waterlogging = await self.nearby_waterlogging(lat=lat, lng=lng, radius_km=5.0)
        community_score = min(100, len(waterlogging) * 20)

        components = [
            HazardComponentOut(
                id="flood",
                label="Flood / rain",
                score=flood_score,
                band=_band(flood_score),
                source=weather_source,
                detail=f"Next 12h rain {rain_12h:.1f} mm",
            ),
            HazardComponentOut(
                id="heat",
                label="Heat",
                score=heat_score,
                band=_band(heat_score),
                source=weather_source,
                detail=f"Heat index {hi:.1f}°C",
            ),
            HazardComponentOut(
                id="storm",
                label="Storm",
                score=storm_score,
                band=_band(storm_score),
                source=weather_source,
                detail=f"Peak gust {gust_kmh:.0f} km/h",
            ),
            HazardComponentOut(
                id="community",
                label="Community reports",
                score=community_score,
                band=_band(community_score),
                source="postgresql",
                detail=f"{len(waterlogging)} waterlogging report(s) within 5 km",
            ),
        ]
        overall = round(
            0.35 * flood_score + 0.25 * heat_score + 0.20 * storm_score + 0.20 * community_score,
            1,
        )
        return HazardSnapshotResponse(
            latitude=lat,
            longitude=lng,
            resilience_score=overall,
            resilience_band=_band(overall),
            components=components,
            fetched_at=now,
        )

    async def division_resilience(self) -> list[DivisionResilienceResponse]:
        rows = (
            await self.db.scalars(
                select(ResilienceScore).order_by(ResilienceScore.recorded_at.desc())
            )
        ).all()
        latest_by_div: dict[str, ResilienceScore] = {}
        for row in rows:
            if row.division not in latest_by_div:
                latest_by_div[row.division] = row

        out: list[DivisionResilienceResponse] = []
        for div, (lat, lng) in BD_DIVISIONS.items():
            saved = latest_by_div.get(div)
            score = saved.score if saved else 25.0
            band = saved.band if saved else _band(score)
            out.append(
                DivisionResilienceResponse(
                    division=div,
                    latitude=lat,
                    longitude=lng,
                    score=score,
                    band=band,
                )
            )
        return out

    async def nearest_facilities(
        self,
        *,
        lat: float,
        lng: float,
        kind: str | None = None,
        limit: int = 5,
    ) -> list[FacilityResponse]:
        validate_wgs84(lat, lng)
        items = [
            f for f in BD_FACILITIES if kind is None or f["kind"] == kind
        ]
        scored = [
            FacilityResponse(
                id=f["id"],
                name=f["name"],
                kind=f["kind"],
                latitude=f["lat"],
                longitude=f["lng"],
                distance_km=round(haversine_km(lat, lng, f["lat"], f["lng"]), 3),
            )
            for f in items
        ]
        scored.sort(key=lambda x: x.distance_km)
        return scored[:limit]

    async def nearby_risk_cells(
        self, *, lat: float, lng: float, radius_km: float = 8.0
    ) -> list[dict[str, Any]]:
        validate_wgs84(lat, lng)
        cells = (await self.db.scalars(select(RiskCell))).all()
        out: list[dict[str, Any]] = []
        for cell in cells:
            parsed = _parse_wkt(str(cell.location))
            if parsed is None:
                continue
            clat, clng = parsed
            if haversine_km(lat, lng, clat, clng) <= radius_km:
                out.append(
                    {
                        "geohash": cell.geohash,
                        "score": cell.risk_score,
                        "band": cell.band,
                        "dominant_type": cell.dominant_type,
                        "hourly": list(cell.hourly_distribution or []),
                    }
                )
        return out

    async def nearby_waterlogging(
        self,
        *,
        lat: float,
        lng: float,
        radius_km: float = 2.0,
    ) -> list[dict[str, Any]]:
        validate_wgs84(lat, lng)
        alerts = (
            await self.db.scalars(
                select(DangerAlert).where(
                    DangerAlert.alert_type == "Waterlogging",
                    DangerAlert.status == "active",
                )
            )
        ).all()
        out: list[dict[str, Any]] = []
        for a in alerts:
            a_lat, a_lng = _parse_wkt(a.location)
            if a_lat is None or a_lng is None:
                continue
            km = haversine_km(lat, lng, a_lat, a_lng)
            if km <= radius_km:
                out.append(
                    {
                        "id": str(a.id),
                        "title": a.title,
                        "water_depth_level": a.water_depth_level,
                        "severity": a.severity,
                        "distance_km": round(km, 3),
                        "latitude": a_lat,
                        "longitude": a_lng,
                    }
                )
        return out

    async def area_risk(self, *, lat: float, lng: float, radius_km: float = 3.0) -> dict[str, Any]:
        validate_wgs84(lat, lng)
        cells = (await self.db.scalars(select(RiskCell))).all()
        nearby_cells: list[tuple[float, RiskCell]] = []
        for c in cells:
            c_lat, c_lng = _parse_wkt(c.location)
            if c_lat is None or c_lng is None:
                continue
            km = haversine_km(lat, lng, c_lat, c_lng)
            if km <= radius_km:
                nearby_cells.append((km, c))
        if not nearby_cells:
            return {"band": "unknown", "score": 0.0, "cell_count": 0}
        avg_score = sum(c.risk_score for _, c in nearby_cells) / len(nearby_cells)
        return {
            "band": _band(avg_score),
            "score": round(avg_score, 2),
            "cell_count": len(nearby_cells),
        }

    async def nearby_flood_cells(self, *, lat: float, lng: float, radius_km: float = 5.0) -> list[dict[str, Any]]:
        validate_wgs84(lat, lng)
        cells = (await self.db.scalars(select(FloodCell))).all()
        out: list[dict[str, Any]] = []
        for c in cells:
            c_lat, c_lng = _parse_wkt(c.location)
            if c_lat is None or c_lng is None:
                continue
            km = haversine_km(lat, lng, c_lat, c_lng)
            if km <= radius_km:
                out.append(
                    {
                        "geohash": c.geohash,
                        "depth_estimate_m": c.depth_estimate_m,
                        "predicted_risk": c.predicted_risk,
                        "distance_km": round(km, 3),
                    }
                )
        return out

    async def plan_safer_route(self, payload: SaferRouteRequest) -> SaferRouteResponse:
        validate_wgs84(payload.from_lat, payload.from_lng, payload.crs)
        validate_wgs84(payload.to_lat, payload.to_lng, payload.crs)

        mid_lat = (payload.from_lat + payload.to_lat) / 2.0
        mid_lng = (payload.from_lng + payload.to_lng) / 2.0
        waterlogging = await self.nearby_waterlogging(lat=mid_lat, lng=mid_lng, radius_km=5.0)
        hazard_circles = [(w["latitude"], w["longitude"], 180.0) for w in waterlogging]
        avoid_rings = [circle_to_polygon(lat, lng, rad) for lat, lng, rad in hazard_circles]

        try:
            geojson = await self.ors.foot_walking_route(
                from_lat=payload.from_lat,
                from_lng=payload.from_lng,
                to_lat=payload.to_lat,
                to_lng=payload.to_lng,
                avoid_rings=avoid_rings or None,
            )
            feat = geojson["features"][0]
            coords = [[float(c[1]), float(c[0])] for c in feat["geometry"]["coordinates"]]
            summary = feat["properties"]["summary"]
            crossed = count_hazard_crossings(
                [(p[0], p[1]) for p in coords],
                hazard_circles,
            )
            return SaferRouteResponse(
                points=coords,
                distance_m=float(summary["distance"]),
                duration_s=float(summary["duration"]),
                hazards_crossed=crossed,
                source="openrouteservice",
            )
        except Exception:
            # Deterministic fallback polyline when ORS is unavailable
            d_lat = payload.to_lat - payload.from_lat
            d_lng = payload.to_lng - payload.from_lng
            pts = [
                [payload.from_lat, payload.from_lng],
                [payload.from_lat + d_lat * 0.5, payload.from_lng + d_lng * 0.5],
                [payload.to_lat, payload.to_lng],
            ]
            dist_m = haversine_km(payload.from_lat, payload.from_lng, payload.to_lat, payload.to_lng) * 1000.0
            crossed = count_hazard_crossings([(p[0], p[1]) for p in pts], hazard_circles)
            return SaferRouteResponse(
                points=pts,
                distance_m=round(dist_m, 1),
                duration_s=round(dist_m / 1.3, 1),
                hazards_crossed=crossed,
                source="fallback",
            )
