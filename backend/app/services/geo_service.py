import math
from typing import Iterable

from fastapi import HTTPException, status

EARTH_RADIUS_KM = 6371.0
SUPPORTED_CRS = "EPSG:4326"


def validate_wgs84(lat: float, lng: float, crs: str = SUPPORTED_CRS) -> tuple[float, float]:
    """Validate WGS84 (EPSG:4326) coordinates."""
    if crs.upper() != SUPPORTED_CRS:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Unsupported CRS '{crs}'. Expected {SUPPORTED_CRS}.",
        )
    if math.isnan(lat) or math.isnan(lng) or not (-90.0 <= lat <= 90.0) or not (-180.0 <= lng <= 180.0):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Coordinates out of WGS84 bounds",
        )
    return lat, lng


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return EARTH_RADIUS_KM * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def point_in_polygon(lat: float, lng: float, ring: list[tuple[float, float]]) -> bool:
    """Ray-casting point-in-polygon check for closed or open (lat, lng) rings."""
    if len(ring) < 3:
        return False
    inside = False
    j = len(ring) - 1
    for i in range(len(ring)):
        yi, xi = ring[i]
        yj, xj = ring[j]
        intersects = ((yi > lat) != (yj > lat)) and (
            lng < (xj - xi) * (lat - yi) / ((yj - yi) if (yj - yi) != 0 else 1e-12) + xi
        )
        if intersects:
            inside = not inside
        j = i
    return inside


def circle_to_polygon(lat: float, lng: float, radius_m: float, steps: int = 8) -> list[list[float]]:
    """Build a closed GeoJSON [lng, lat] ring around a hazard point for ORS avoid_polygons."""
    d_lat = (radius_m / 1000.0) / 110.574
    cos_lat = max(0.1, math.cos(math.radians(lat)))
    d_lng = (radius_m / 1000.0) / (111.320 * cos_lat)
    ring: list[list[float]] = []
    for i in range(steps):
        angle = 2 * math.pi * i / steps
        ring.append([
            round(lng + d_lng * math.cos(angle), 6),
            round(lat + d_lat * math.sin(angle), 6),
        ])
    ring.append(ring[0])
    return ring


def count_hazard_crossings(
    route_points: Iterable[tuple[float, float]],
    hazards: list[tuple[float, float, float]],
) -> int:
    """Count how many hazard circles (lat, lng, radius_m) a route polyline intersects."""
    pts = list(route_points)
    crossed = 0
    for h_lat, h_lng, radius_m in hazards:
        radius_km = radius_m / 1000.0
        if any(haversine_km(p_lat, p_lng, h_lat, h_lng) <= radius_km for p_lat, p_lng in pts):
            crossed += 1
    return crossed
