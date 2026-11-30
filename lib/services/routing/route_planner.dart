import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../core/feature_flags.dart';
import '../../core/geo/geohash.dart';
import '../../core/geo/haversine.dart';
import '../../core/geo/hazard_polygon.dart';
import '../../core/logger.dart';
import '../ai/risk_service.dart';
import '../ai/route_score.dart';
import '../danger_alert_service.dart';
import '../synthetic_data_service.dart';
import 'lit_road_service.dart';
import 'ors_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ScoredRoute {
  ScoredRoute(this.route, this.risk, this.utility, {this.isFallback = false});
  final OrsRoute route;
  final RouteOptionScore risk;
  double utility;
  bool litKnown = false;
  double litFraction = 0;
  int hazardsCrossed = 0;
  bool avoidsWaterlogging = false;
  final bool isFallback;
}

class RoutePlanner {
  final OrsService _ors = OrsService();
  static const bool _fairDemoRequiresKey = bool.fromEnvironment('FAIR_DEMO', defaultValue: false);

  List<LatLng> _fallbackPolyline(LatLng from, LatLng to) {
    final dLat = to.latitude - from.latitude;
    final dLng = to.longitude - from.longitude;
    return [
      from,
      LatLng(from.latitude + dLat * 0.25 + 0.0003, from.longitude + dLng * 0.2),
      LatLng(from.latitude + dLat * 0.5 - 0.0002, from.longitude + dLng * 0.55),
      LatLng(from.latitude + dLat * 0.75 + 0.0003, from.longitude + dLng * 0.8),
      to,
    ];
  }

  List<LatLng> _ring(String hash) {
    final bounds = GeoHash.decode(hash);
    return [
      LatLng(bounds.south, bounds.west),
      LatLng(bounds.north, bounds.west),
      LatLng(bounds.north, bounds.east),
      LatLng(bounds.south, bounds.east),
      LatLng(bounds.south, bounds.west),
    ];
  }

  Future<List<({double lat, double lng, double radiusM, String type})>> _hazardPoints(
    double midLat,
    double midLng,
  ) async {
    if (!FeatureFlags.instance.floodRouting && !FeatureFlags.instance.waterlogging) {
      return const [];
    }
    final out = <({double lat, double lng, double radiusM, String type})>[];
    try {
      final alerts = await DangerAlertService().getActiveAlerts().first;
      for (final alert in alerts) {
        final type = alert.alertType;
        final point = alert.location;
        final depth = alert.depth;
        final waterBad = type == 'Waterlogging' && (depth == 'knee' || depth == 'waist' || depth == 'impassable');
        final urban = type == 'Open Manhole' || type == 'Fallen Tree or Pole' || type == 'Live Wire' || type == 'Road Blocked';
        if (!waterBad && !urban) continue;
        final dLat = (point.latitude - midLat).abs();
        final dLng = (point.longitude - midLng).abs();
        if (dLat > 0.08 || dLng > 0.08) continue;
        final radius = type == 'Live Wire' || depth == 'impassable' ? 150.0 : waterBad ? 100.0 : 60.0;
        out.add((lat: point.latitude, lng: point.longitude, radiusM: radius, type: type));
      }
    } catch (error, stack) {
      appLog('Hazard route load failed', error, stack);
    }
    if (SyntheticDataService.allowSamples) {
      out.addAll(
        SyntheticDataService.instance.getSyntheticHazardPoints(midLat, midLng).where((h) {
          final dLat = (h.lat - midLat).abs();
          final dLng = (h.lng - midLng).abs();
          return dLat <= 0.08 && dLng <= 0.08;
        }),
      );
    }
    return out;
  }

  Future<List<ScoredRoute>> plan(
    LatLng from,
    LatLng to, {
    double saferWeight = 0.6,
    bool womenMode = false,
    String profile = 'foot-walking',
  }) async {
    final midLat = (from.latitude + to.latitude) / 2;
    final midLng = (from.longitude + to.longitude) / 2;
    final risk = await RiskService.instance.loadAround(midLat, midLng, radiusKm: 8);
    final hour = DateTime.now().hour;
    final layer = womenMode ? 'harassment' : 'all';
    final weight = womenMode ? math.max(saferWeight, 0.8) : saferWeight;
    final hazards = await _hazardPoints(midLat, midLng);
    final candidates = <OrsRoute>[];
    var usedFallback = false;
    try {
      candidates.addAll(await _ors.route(from, to, profile: profile, alternatives: true));
    } catch (error, stack) {
      appLog('ORS primary route failed', error, stack);
      if (_fairDemoRequiresKey) {
        rethrow;
      }
    }
    final hot = risk.values
        .where((cell) => cell.band == 'high' || cell.band == 'moderate')
        .map((cell) => _ring(cell.geohash))
        .take(40)
        .toList();
    if (hot.isNotEmpty) {
      try {
        candidates.addAll(await _ors.route(
          from,
          to,
          profile: profile,
          avoid: hot,
          label: L10n.t('Avoids high-report areas'),
        ));
      } catch (error, stack) {
        appLog('Avoid high-report route failed', error, stack);
      }
    }
    if (hazards.isNotEmpty) {
      final avoid = [
        for (final hazard in hazards.take(25))
          circleAvoidPolygon(hazard.lat, hazard.lng, radiusM: hazard.radiusM),
      ];
      try {
        candidates.addAll(await _ors.route(
          from,
          to,
          profile: profile,
          avoid: avoid,
          label: L10n.t('Avoids waterlogged roads'),
        ));
      } catch (error, stack) {
        appLog('Avoid waterlogging route failed', error, stack);
      }
    }
    if (candidates.isEmpty) {
      if (_fairDemoRequiresKey) {
        throw Exception('ORS key missing or routing failed. Pass --dart-define=ORS_KEY=...');
      }
      usedFallback = true;
      final points = _fallbackPolyline(from, to);
      final distM = haversineKm(from.latitude, from.longitude, to.latitude, to.longitude) * 1250;
      final durS = (distM / 1.3).round();
      candidates.add(OrsRoute(
        'Sample corridor (live routing unavailable)',
        points,
        distM,
        durS.toDouble(),
      ));
    }
    final scored = [
      for (final route in candidates)
        ScoredRoute(
          route,
          scoreRoute(
            distanceM: route.distanceM,
            durationS: route.durationS,
            points: [
              for (final point in route.points) (latitude: point.latitude, longitude: point.longitude),
            ],
            cellScoreAt: (lat, lng) => RiskService.instance.scoreAt(lat, lng, hour: hour, layer: layer),
          ),
          0,
          isFallback: usedFallback,
        ),
    ];
    final maxRisk = scored.map((item) => item.risk.riskScore).fold<double>(0.0001, (a, b) => a > b ? a : b);
    final minDuration = scored.map((item) => item.route.durationS).reduce((a, b) => a < b ? a : b);
    for (final item in scored) {
      final riskNorm = item.risk.riskScore / maxRisk;
      final timeNorm = (item.route.durationS / minDuration - 1).clamp(0.0, 1.0);
      final crossed = hazardPenalty(
        routePoints: [
          for (final point in item.route.points) (lat: point.latitude, lng: point.longitude),
        ],
        hazards: [
          for (final hazard in hazards) (lat: hazard.lat, lng: hazard.lng, radiusM: hazard.radiusM),
        ],
      );
      item.hazardsCrossed = crossed.round();
      item.avoidsWaterlogging = item.route.label.contains('waterlogged');
      item.utility = weight * riskNorm + (1 - weight) * timeNorm + 0.12 * crossed;
    }
    if (womenMode) {
      final limit = scored.length < 3 ? scored.length : 3;
      for (var i = 0; i < limit; i++) {
        try {
          final lit = await LitRoadService().check(scored[i].route.points);
          scored[i].litKnown = lit.hasData;
          scored[i].litFraction = lit.fraction;
          if (lit.hasData) scored[i].utility -= 0.15 * lit.fraction;
        } catch (error, stack) {
          appLog('Lit road check failed', error, stack);
        }
      }
    }
    scored.sort((a, b) => a.utility.compareTo(b.utility));
    return scored;
  }
}
