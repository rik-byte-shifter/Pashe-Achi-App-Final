import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../../core/logger.dart';
import 'tflite_isolate_runner.dart';

class FloodLstmResult {
  const FloodLstmResult({
    required this.probability,
    required this.source,
  });

  final double probability;
  final String source; // tflite | heuristic
}

class FloodLstmPredictor {
  FloodLstmPredictor._();
  static final FloodLstmPredictor instance = FloodLstmPredictor._();

  static const assetModel = 'assets/ml/flood_lstm.tflite';
  static const assetElevation = 'assets/ml/bd_elevation.json';
  /// Features: rain3h, rain6h, rain12h, humidity01, elevationNorm
  static const featureCount = 5;

  TfliteIsolateRunner? _runner;
  Map<String, double> _elevByCity = const {};
  bool _ready = false;
  bool _initialized = false;

  bool get isReady => _ready;

  Future<void> init() async {
    if (_initialized || onDeviceMlForceHeuristics) {
      _initialized = true;
      return;
    }
    _initialized = true;
    try {
      _runner = await TfliteIsolateRunner.load(assetModel);
      _ready = _runner != null;
      try {
        final raw = await rootBundle.loadString(assetElevation);
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _elevByCity = {
            for (final e in decoded.entries)
              e.key.toString(): (e.value as num).toDouble(),
          };
        }
      } catch (_) {
        _elevByCity = const {};
      }
      appLog('FloodLstmPredictor ready=$_ready elevCities=${_elevByCity.length}');
    } catch (error, stack) {
      _ready = false;
      appLog('FloodLstmPredictor init failed', error, stack);
    }
  }

  Future<FloodLstmResult> predict({
    required double rain3hMm,
    required double rain6hMm,
    required double rain12hMm,
    required double humidityPct,
    required double elevationM,
  }) async {
    if (!_initialized) await init();
    final features = [
      rain3hMm / 50.0,
      rain6hMm / 80.0,
      rain12hMm / 120.0,
      (humidityPct / 100.0).clamp(0.0, 1.0),
      (1.0 - (elevationM / 50.0).clamp(0.0, 1.0)),
    ];

    final heuristic = heuristicProbability(
      rain3hMm: rain3hMm,
      rain6hMm: rain6hMm,
      rain12hMm: rain12hMm,
      humidityPct: humidityPct,
      elevationM: elevationM,
    );

    if (_ready && _runner != null) {
      final scores = await _runner!.runFlat(
        input: features,
        inputShape: [1, featureCount],
        outputLength: 1,
      );
      if (scores != null && scores.isNotEmpty) {
        var p = scores.first.clamp(0.0, 1.0);
        // Keep TFLite grounded when forecast rain is nearly dry.
        if (rain12hMm < 1.0) {
          p = math.min(p, heuristic + 0.05);
        } else if (rain12hMm < 5.0) {
          p = (0.65 * p) + (0.35 * heuristic);
        }
        return FloodLstmResult(probability: p.clamp(0.0, 1.0), source: 'tflite');
      }
    }
    return FloodLstmResult(probability: heuristic, source: 'heuristic');
  }

  static double heuristicProbability({
    required double rain3hMm,
    required double rain6hMm,
    required double rain12hMm,
    required double humidityPct,
    required double elevationM,
  }) {
    // Negligible rain → low basin risk even on flat urban land.
    if (rain12hMm < 0.5 && rain3hMm < 0.2) {
      return (0.02 + 0.01 * (humidityPct / 100)).clamp(0.0, 0.08);
    }
    final hourly3 = rain3hMm / 3.0;
    final z = -2.4 +
        0.14 * rain3hMm +
        0.07 * rain6hMm +
        0.035 * rain12hMm +
        0.012 * (humidityPct - 60) +
        0.045 * math.max(0, 12 - elevationM) +
        0.1 * math.max(0, hourly3 - 7.6);
    return (1 / (1 + math.exp(-z))).clamp(0.0, 1.0);
  }

  static int fuseScore({required int apiScore, required double probability}) {
    if (apiScore < 0) {
      return (probability * 100).round().clamp(0, 100);
    }
    final fused = (0.5 * apiScore) + (0.5 * probability * 100);
    return fused.round().clamp(0, 100);
  }

  static String bandForScore(int score) {
    if (score < 0) return 'insufficient data';
    if (score >= 85) return 'Severe';
    if (score >= 70) return 'High';
    if (score >= 45) return 'Moderate';
    return 'Low';
  }

  /// Elevation for Bangladesh urban basins from DEM lookup (Open-Meteo elevation /
  /// SRTM-derived station table) with haversine fallback.
  double elevationProxy(double lat, double lng) {
    if (_elevByCity.isNotEmpty) {
      // Nearest known city key among the curated basin set.
      const cities = <(String, double, double)>[
        ('dhaka', 23.81, 90.41),
        ('chittagong', 22.36, 91.78),
        ('sylhet', 24.89, 91.87),
        ('khulna', 22.85, 89.54),
        ('rajshahi', 24.37, 88.60),
        ('barisal', 22.70, 90.37),
        ('rangpur', 25.74, 89.25),
        ('cox', 21.43, 91.98),
        ('comilla', 23.46, 91.18),
        ('mymensingh', 24.75, 90.41),
      ];
      var bestKey = 'dhaka';
      var bestDist = double.infinity;
      for (final (key, clat, clng) in cities) {
        final d = _haversineKm(lat, lng, clat, clng);
        if (d < bestDist) {
          bestDist = d;
          bestKey = key;
        }
      }
      final elev = _elevByCity[bestKey];
      if (elev != null) return elev;
    }
    final dhaka = _haversineKm(lat, lng, 23.81, 90.41);
    final ctg = _haversineKm(lat, lng, 22.36, 91.78);
    final sylhet = _haversineKm(lat, lng, 24.89, 91.87);
    if (dhaka < 40) return 9;
    if (sylhet < 40) return 17;
    if (ctg < 40) return 7;
    return 15;
  }

  static double sumRain(List<double> hourly, int hours) {
    if (hourly.isEmpty) return 0;
    final n = math.min(hours, hourly.length);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += hourly[i];
    }
    return sum;
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  static double _rad(double deg) => deg * math.pi / 180;
}
