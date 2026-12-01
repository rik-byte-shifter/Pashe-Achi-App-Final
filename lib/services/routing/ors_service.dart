import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../core/logger.dart';

class OrsRoute {
  OrsRoute(this.label, this.points, this.distanceM, this.durationS);
  final String label;
  final List<LatLng> points;
  final double distanceM;
  final double durationS;
}

/// Street routing. Uses OpenRouteService when `--dart-define=ORS_KEY=...` is
/// given, and otherwise (or when ORS fails) the free, keyless OSRM servers run
/// by FOSSGIS on OpenStreetMap data.
class OrsService {
  static const String _keyEnv = String.fromEnvironment(
    'ORS_KEY',
    defaultValue: 'eyJvcmciOiI1YjNjZTM1OTc4NTExMTAwMDFjZjYyNDgiLCJpZCI6Ijk5NTI0NmU1Zjk2NTQyZTRhMjc5YTA3OTIyZDA1YWRiIiwiaCI6Im11cm11cjY0In0=',
  );
  static const _base = String.fromEnvironment('ORS_BASE', defaultValue: 'https://api.openrouteservice.org');
  static const _osrmBase = String.fromEnvironment('OSRM_BASE', defaultValue: 'https://routing.openstreetmap.de');

  static bool _orsDisabled = false;

  static bool get hasConfiguredKey => _keyEnv.isNotEmpty || !_base.contains('openrouteservice.org');

  Future<List<OrsRoute>> walk(
    LatLng from,
    LatLng to, {
    bool alternatives = false,
    List<List<LatLng>> avoid = const [],
    String label = 'Route',
  }) {
    return route(from, to, alternatives: alternatives, avoid: avoid, label: label);
  }

  Future<List<OrsRoute>> route(
    LatLng from,
    LatLng to, {
    String profile = 'foot-walking',
    bool alternatives = false,
    List<List<LatLng>> avoid = const [],
    String label = 'Route',
  }) async {
    if (hasConfiguredKey && !_orsDisabled) {
      try {
        return await _orsRoute(from, to, profile: profile, alternatives: alternatives, avoid: avoid, label: label);
      } catch (error) {
        appLog('ORS routing failed, using OSRM: $error');
      }
    }
    if (avoid.isEmpty) {
      return _osrmRoute([from, to], profile: profile, alternatives: alternatives, label: label);
    }
    return _osrmAvoiding(from, to, profile: profile, avoid: avoid, label: label);
  }

  Future<List<OrsRoute>> _orsRoute(
    LatLng from,
    LatLng to, {
    required String profile,
    required bool alternatives,
    required List<List<LatLng>> avoid,
    required String label,
  }) async {
    final body = <String, dynamic>{
      'coordinates': [
        [from.longitude, from.latitude],
        [to.longitude, to.latitude],
      ],
      'instructions': false,
    };
    if (alternatives) {
      body['alternative_routes'] = {
        'target_count': 3,
        'share_factor': 0.6,
        'weight_factor': 1.6,
      };
    }
    if (avoid.isNotEmpty) {
      body['options'] = {
        'avoid_polygons': {
          'type': 'MultiPolygon',
          'coordinates': [
            for (final ring in avoid) [
              [for (final point in ring) [point.longitude, point.latitude]],
            ],
          ],
        },
      };
    }
    final response = await http
        .post(
          Uri.parse('$_base/v2/directions/$profile/geojson'),
          headers: {
            'Authorization': _keyEnv,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 410) {
      _orsDisabled = true;
    }
    if (response.statusCode != 200) {
      throw Exception('ORS ${response.statusCode}');
    }
    final features = (jsonDecode(response.body)['features'] as List);
    return [
      for (var i = 0; i < features.length; i++)
        OrsRoute(
          alternatives ? (i == 0 ? 'Fastest' : 'Alternative $i') : label,
          [
            for (final coordinate in features[i]['geometry']['coordinates'] as List)
              LatLng((coordinate[1] as num).toDouble(), (coordinate[0] as num).toDouble()),
          ],
          (features[i]['properties']['summary']['distance'] as num).toDouble(),
          (features[i]['properties']['summary']['duration'] as num).toDouble(),
        ),
    ];
  }

  static String _osrmProfilePath(String profile) {
    if (profile.startsWith('driving')) return 'routed-car/route/v1/driving';
    if (profile.startsWith('cycling')) return 'routed-bike/route/v1/bike';
    return 'routed-foot/route/v1/foot';
  }

  Future<List<OrsRoute>> _osrmRoute(
    List<LatLng> waypoints, {
    required String profile,
    required bool alternatives,
    required String label,
  }) async {
    final coords = waypoints.map((p) => '${p.longitude},${p.latitude}').join(';');
    final uri = Uri.parse(
      '$_osrmBase/${_osrmProfilePath(profile)}/$coords'
      '?overview=full&geometries=geojson&steps=false'
      '${alternatives && waypoints.length == 2 ? '&alternatives=3' : ''}',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('OSRM ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['code'] != 'Ok') {
      throw Exception('OSRM ${decoded['code']}');
    }
    final routes = decoded['routes'] as List;
    return [
      for (var i = 0; i < routes.length; i++)
        OrsRoute(
          alternatives ? (i == 0 ? 'Fastest' : 'Alternative $i') : label,
          [
            for (final coordinate in routes[i]['geometry']['coordinates'] as List)
              LatLng((coordinate[1] as num).toDouble(), (coordinate[0] as num).toDouble()),
          ],
          (routes[i]['distance'] as num).toDouble(),
          (routes[i]['duration'] as num).toDouble(),
        ),
    ];
  }

  /// OSRM has no avoid-polygon option, so try the direct route, its
  /// alternatives, and detours through via-points on either side, keeping the
  /// one that passes through the fewest avoid areas.
  Future<List<OrsRoute>> _osrmAvoiding(
    LatLng from,
    LatLng to, {
    required String profile,
    required List<List<LatLng>> avoid,
    required String label,
  }) async {
    final candidates = <OrsRoute>[];
    try {
      candidates.addAll(await _osrmRoute([from, to], profile: profile, alternatives: true, label: label));
    } catch (error) {
      appLog('OSRM direct route failed: $error');
    }
    final midLat = (from.latitude + to.latitude) / 2;
    final midLng = (from.longitude + to.longitude) / 2;
    final dLat = to.latitude - from.latitude;
    final dLng = to.longitude - from.longitude;
    const scale = 0.3;
    for (final side in const [1.0, -1.0]) {
      final via = LatLng(midLat - dLng * scale * side, midLng + dLat * scale * side);
      try {
        candidates.addAll(await _osrmRoute([from, via, to], profile: profile, alternatives: false, label: label));
      } catch (error) {
        appLog('OSRM detour failed: $error');
      }
    }
    if (candidates.isEmpty) throw Exception('No route available');
    final direct = candidates.first;
    OrsRoute best = direct;
    var bestHits = _hits(direct.points, avoid);
    for (final candidate in candidates.skip(1)) {
      final hits = _hits(candidate.points, avoid);
      final tooLong = candidate.distanceM > direct.distanceM * 1.8;
      if (!tooLong && (hits < bestHits || (hits == bestHits && candidate.distanceM < best.distanceM))) {
        best = candidate;
        bestHits = hits;
      }
    }
    return [OrsRoute(label, best.points, best.distanceM, best.durationS)];
  }

  static int _hits(List<LatLng> points, List<List<LatLng>> polygons) {
    var count = 0;
    final step = math.max(1, points.length ~/ 200);
    for (final polygon in polygons) {
      for (var i = 0; i < points.length; i += step) {
        if (_inside(points[i], polygon)) {
          count++;
          break;
        }
      }
    }
    return count;
  }

  static bool _inside(LatLng p, List<LatLng> ring) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i].longitude, yi = ring[i].latitude;
      final xj = ring[j].longitude, yj = ring[j].latitude;
      final crosses = (yi > p.latitude) != (yj > p.latitude) &&
          p.longitude < (xj - xi) * (p.latitude - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) + xi;
      if (crosses) inside = !inside;
    }
    return inside;
  }
}
