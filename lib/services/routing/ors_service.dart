import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class OrsRoute {
  OrsRoute(this.label, this.points, this.distanceM, this.durationS);
  final String label;
  final List<LatLng> points;
  final double distanceM;
  final double durationS;
}

class OrsService {
  /// Prefer `--dart-define=ORS_KEY=...`. A legacy demo key remains only when
  /// FAIR_DEMO is not forcing honest failures.
  static const String _legacyDemoKey =
      'eyJvcmciOiI1YjNjZTM1OTc4NTExMTAwMDFjZjYyNDgiLCJpZCI6Ijk5NTI0NmU1Zjk2NTQyZTRhMjc5YTA3OTIyZDA1YWRiIiwiaCI6Im11cm11cjY0In0=';
  static const String _keyEnv = String.fromEnvironment('ORS_KEY');
  static const bool _fairDemo = bool.fromEnvironment('FAIR_DEMO', defaultValue: false);
  static String get _key {
    if (_keyEnv.isNotEmpty) return _keyEnv;
    if (_fairDemo) return '';
    return _legacyDemoKey;
  }

  static const _base = String.fromEnvironment('ORS_BASE', defaultValue: 'https://api.openrouteservice.org');

  static bool get hasConfiguredKey => _key.isNotEmpty;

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
    if (_key.isEmpty && _base.contains('openrouteservice.org')) {
      throw Exception('ORS key missing');
    }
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
            'Authorization': _key,
            'Content-Type': 'application/json',
            'User-Agent': 'PasheAchiStudentApp/1.0',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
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
}
