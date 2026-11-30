import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class LitResult {
  const LitResult(this.fraction, this.hasData);
  final double fraction;
  final bool hasData;
}

class LitRoadService {
  Future<LitResult> check(List<LatLng> route) async {
    if (route.length < 2) return const LitResult(0, false);
    final lats = route.map((point) => point.latitude);
    final lngs = route.map((point) => point.longitude);
    const pad = 0.001;
    final south = lats.reduce(math.min) - pad;
    final north = lats.reduce(math.max) + pad;
    final west = lngs.reduce(math.min) - pad;
    final east = lngs.reduce(math.max) + pad;
    final query = '[out:json][timeout:20];way["highway"]["lit"="yes"]($south,$west,$north,$east);out geom;';
    final response = await http
        .post(
          Uri.parse('https://overpass-api.de/api/interpreter'),
          body: {'data': query},
          headers: {'User-Agent': 'PasheAchiStudentApp/1.0'},
        )
        .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) return const LitResult(0, false);
    final ways = <List<LatLng>>[];
    for (final element in jsonDecode(response.body)['elements'] as List) {
      final geometry = element['geometry'] as List?;
      if (geometry == null) continue;
      ways.add([
        for (final point in geometry) LatLng((point['lat'] as num).toDouble(), (point['lon'] as num).toDouble()),
      ]);
    }
    if (ways.isEmpty) return const LitResult(0, false);
    final samples = _resample(route, 50);
    var lit = 0;
    for (final point in samples) {
      if (ways.any((way) => _distToPolylineM(point, way) < 25)) lit++;
    }
    return LitResult(samples.isEmpty ? 0 : lit / samples.length, true);
  }

  List<LatLng> _resample(List<LatLng> points, double stepM) {
    const distance = Distance();
    final out = <LatLng>[points.first];
    var accumulated = 0.0;
    for (var i = 1; i < points.length; i++) {
      accumulated += distance(points[i - 1], points[i]);
      if (accumulated >= stepM) {
        out.add(points[i]);
        accumulated = 0;
      }
    }
    return out;
  }

  double _distToPolylineM(LatLng point, List<LatLng> line) {
    var best = double.infinity;
    for (var i = 0; i < line.length - 1; i++) {
      best = math.min(best, _segM(point, line[i], line[i + 1]));
    }
    return best;
  }

  double _segM(LatLng point, LatLng a, LatLng b) {
    const metresPerLat = 111320.0;
    final metresPerLng = 111320.0 * math.cos(point.latitude * math.pi / 180);
    final ax = (a.longitude - point.longitude) * metresPerLng;
    final ay = (a.latitude - point.latitude) * metresPerLat;
    final bx = (b.longitude - point.longitude) * metresPerLng;
    final by = (b.latitude - point.latitude) * metresPerLat;
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + t * dx;
    final cy = ay + t * dy;
    return math.sqrt(cx * cx + cy * cy);
  }
}
