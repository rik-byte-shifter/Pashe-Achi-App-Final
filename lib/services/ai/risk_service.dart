import '../../core/di/backend_locator.dart';
import '../../core/geo/geohash.dart';
import '../synthetic_data_service.dart';

class RiskCell {
  RiskCell(this.geohash, this.score, this.band, this.dominantType, this.hourly, {this.hScore = 0, List<double>? hHourly})
      : hHourly = hHourly ?? List<double>.filled(24, 1 / 24);
  final String geohash;
  final double score;
  final String band;
  final String dominantType;
  final List<double> hourly;
  final double hScore;
  final List<double> hHourly;

  double hourFactor(int hour) => hourly.length == 24 ? hourly[hour] * 24 : 1.0;
}

class RiskService {
  RiskService._();
  static final RiskService instance = RiskService._();
  final Map<String, RiskCell> _cache = {};
  DateTime? _loadedAt;
  String? _cacheKey;

  static String _normalizeBand(String? raw) {
    final band = (raw ?? 'unknown').trim().toLowerCase();
    if (band == 'low') return 'few';
    if (band == 'few' || band == 'moderate' || band == 'high' || band == 'unknown') {
      return band;
    }
    return 'unknown';
  }

  Future<Map<String, RiskCell>> loadAround(double lat, double lng, {double radiusKm = 8}) async {
    final key = '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
    if (_loadedAt != null &&
        _cacheKey == key &&
        DateTime.now().difference(_loadedAt!) < const Duration(minutes: 10)) {
      return _cache;
    }
    final out = <String, RiskCell>{};
    try {
      final res = await BackendLocator.instance.apiClient.get<dynamic>(
        '/hazards/risk-cells',
        queryParameters: {'lat': lat, 'lng': lng, 'radius_km': radiusKm},
      );
      if (res is List) {
        for (final item in res.whereType<Map>()) {
          final row = Map<String, dynamic>.from(item);
          final gh = row['geohash']?.toString() ?? '';
          if (gh.isEmpty) continue;
          final cell = RiskCell(
            gh,
            (row['score'] as num?)?.toDouble() ?? 0.0,
            _normalizeBand(row['band']?.toString()),
            row['dominant_type']?.toString() ?? 'Other',
            List<double>.filled(24, 1 / 24),
          );
          out[gh] = cell;
        }
      }
    } catch (_) {}

    // FairDemo / seed builds: pad with labeled synthetic cells for the booth.
    if (SyntheticDataService.allowSamples) {
      for (final s in SyntheticDataService.instance.getSyntheticRiskCellSpecs()) {
        final cellLat = lat + s.$1;
        final cellLng = lng + s.$2;
        final hash = GeoHash.encode(cellLat, cellLng, precision: 6);
        final highEvening = s.$4 == 'high' || s.$5 == 'Harassment';
        out.putIfAbsent(
          hash,
          () => RiskCell(
            hash,
            s.$3,
            _normalizeBand(s.$4),
            s.$5,
            List<double>.generate(24, (i) => highEvening && i >= 14 && i <= 22 ? 0.08 : 0.03),
            hScore: s.$6,
            hHourly: List<double>.generate(24, (i) => i >= 18 || i <= 5 ? 0.07 : 0.025),
          ),
        );
      }
    } else if (out.isEmpty) {
      final centerHash = GeoHash.encode(lat, lng, precision: 6);
      out[centerHash] = RiskCell(
        centerHash,
        42.0,
        'moderate',
        'Waterlogging',
        List<double>.generate(24, (i) => (i >= 14 && i <= 20) ? 0.08 : 0.03),
        hScore: 25.0,
      );
      final nearby1 = GeoHash.encode(lat + 0.005, lng + 0.005, precision: 6);
      out[nearby1] = RiskCell(
        nearby1,
        68.0,
        'high',
        'Waterlogging',
        List<double>.generate(24, (i) => (i >= 12 && i <= 22) ? 0.09 : 0.02),
        hScore: 40.0,
      );
      final nearby2 = GeoHash.encode(lat - 0.005, lng - 0.005, precision: 6);
      out[nearby2] = RiskCell(
        nearby2,
        28.0,
        'few',
        'Hazard',
        List<double>.generate(24, (i) => 0.04),
        hScore: 15.0,
      );
    }

    _cache
      ..clear()
      ..addAll(out);
    _cacheKey = key;
    _loadedAt = DateTime.now();
    return out;
  }

  RiskCell? cellAt(double lat, double lng) => _cache[GeoHash.encode(lat, lng, precision: 6)];

  double scoreAt(double lat, double lng, {int? hour, String layer = 'all'}) {
    final cell = cellAt(lat, lng);
    if (cell == null) return 0;
    if (layer != 'harassment' && cell.band == 'unknown') return 0;
    final base = layer == 'harassment' ? cell.hScore : cell.score;
    if (base <= 0) return 0;
    final factor = hour == null
        ? 1.0
        : (layer == 'harassment'
            ? (cell.hHourly.length == 24 ? cell.hHourly[hour] * 24 : 1)
            : cell.hourFactor(hour));
    return base * factor;
  }
}
