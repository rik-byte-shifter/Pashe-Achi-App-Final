import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Approximate a circle with an 8-gon for ORS avoid_polygons.
List<LatLng> circleAvoidPolygon(double lat, double lng, {double radiusM = 100}) {
  const points = 8;
  final out = <LatLng>[];
  final latRad = lat * math.pi / 180;
  final metersPerDegLat = 111320.0;
  final metersPerDegLng = 111320.0 * math.cos(latRad);
  for (var i = 0; i <= points; i++) {
    final angle = 2 * math.pi * i / points;
    final dLat = (radiusM * math.sin(angle)) / metersPerDegLat;
    final dLng = (radiusM * math.cos(angle)) / metersPerDegLng;
    out.add(LatLng(lat + dLat, lng + dLng));
  }
  return out;
}

double hazardPenalty({
  required List<({double lat, double lng})> routePoints,
  required List<({double lat, double lng, double radiusM})> hazards,
}) {
  if (hazards.isEmpty || routePoints.isEmpty) return 0;
  var hits = 0;
  for (final hazard in hazards) {
    for (final point in routePoints) {
      final dLat = (point.lat - hazard.lat) * 111320;
      final dLng = (point.lng - hazard.lng) * 111320 * math.cos(point.lat * math.pi / 180);
      final dist = math.sqrt(dLat * dLat + dLng * dLng);
      if (dist <= hazard.radiusM) {
        hits += 1;
        break;
      }
    }
  }
  return hits.toDouble();
}
