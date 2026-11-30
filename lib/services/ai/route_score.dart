import 'dart:math' as math;

import 'risk_math.dart';

class RouteOptionScore {
  const RouteOptionScore({
    required this.distanceM,
    required this.durationS,
    required this.riskScore,
    required this.band,
    required this.reasons,
  });

  final double distanceM;
  final double durationS;
  final double riskScore;
  final RiskBand band;
  final List<String> reasons;
}

/// Samples a straight polyline every [stepM] meters and sums cell scores.
RouteOptionScore scoreRoute({
  required double distanceM,
  required double durationS,
  required List<({double latitude, double longitude})> points,
  required double Function(double latitude, double longitude) cellScoreAt,
  double stepM = 50,
}) {
  if (points.length < 2) {
    return RouteOptionScore(
      distanceM: distanceM,
      durationS: durationS,
      riskScore: 0,
      band: RiskBand.unknown,
      reasons: const ['Not enough points'],
    );
  }
  var total = 0.0;
  var samples = 0;
  for (var i = 0; i < points.length - 1; i++) {
    final start = points[i];
    final end = points[i + 1];
    final segment = _meters(start, end);
    final steps = segment <= 0 ? 1 : (segment / stepM).ceil();
    for (var step = 0; step <= steps; step++) {
      final t = steps == 0 ? 0.0 : step / steps;
      final lat = start.latitude + (end.latitude - start.latitude) * t;
      final lng = start.longitude + (end.longitude - start.longitude) * t;
      total += cellScoreAt(lat, lng);
      samples += 1;
    }
  }
  final average = samples == 0 ? 0.0 : total / samples;
  final band = riskBand(score: average, weightedCount: samples >= 3 ? 3 : samples.toDouble());
  return RouteOptionScore(
    distanceM: distanceM,
    durationS: durationS,
    riskScore: average,
    band: band,
    reasons: ['Reports along this path: ${riskLabel(band)}'],
  );
}

double _meters(
  ({double latitude, double longitude}) a,
  ({double latitude, double longitude}) b,
) {
  const metersPerDegreeLat = 111320.0;
  final metersPerDegreeLng = 111320.0 * math.cos(a.latitude * math.pi / 180);
  final dLat = (a.latitude - b.latitude) * metersPerDegreeLat;
  final dLng = (a.longitude - b.longitude) * metersPerDegreeLng;
  return math.sqrt(dLat * dLat + dLng * dLng);
}
