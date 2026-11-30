import 'dart:math' as math;

import '../../../core/logger.dart';
import 'tflite_isolate_runner.dart';

class HarCrashResult {
  const HarCrashResult({
    required this.label,
    required this.scores,
    required this.emergencyProbability,
    required this.source,
  });

  final String label;
  final Map<String, double> scores;
  final double emergencyProbability;
  final String source;

  bool get shouldTrigger =>
      emergencyProbability >= HarCrashClassifier.triggerThreshold;
}

class HarCrashClassifier {
  HarCrashClassifier._();
  static final HarCrashClassifier instance = HarCrashClassifier._();

  static const triggerThreshold = 0.85;
  static const peakGateG = 2.2;
  static const win = 100;
  static const assetModel = 'assets/ml/har_crash.tflite';

  static const labels = <String>[
    'Walking',
    'Running',
    'Stairs',
    'Hard Fall',
    'High-G Vehicle Impact',
    'User Pursued/Running',
  ];

  static const hardFallIndex = 3;
  static const crashIndex = 4;

  TfliteIsolateRunner? _runner;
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
      appLog('HarCrashClassifier ready=$_ready');
    } catch (error, stack) {
      _ready = false;
      appLog('HarCrashClassifier init failed', error, stack);
    }
  }

  /// [window] rows of `[ax/g, ay/g, az/g, gx/5, gy/5, gz/5]` length 100.
  Future<HarCrashResult> classify(List<List<double>> window) async {
    if (!_initialized) await init();
    if (window.length < win) {
      return HarCrashResult(
        label: 'Walking',
        scores: {for (final l in labels) l: l == 'Walking' ? 1.0 : 0.0},
        emergencyProbability: 0,
        source: 'heuristic',
      );
    }

    final peakG = window.map(_magG).reduce(math.max);

    if (_ready && _runner != null) {
      final flat = <double>[
        for (final row in window.take(win)) ...row,
      ];
      final scores = await _runner!.runFlat(
        input: flat,
        inputShape: [1, win, 6],
        outputLength: labels.length,
      );
      if (scores != null && scores.length >= labels.length) {
        final mapped = {
          for (var i = 0; i < labels.length; i++) labels[i]: scores[i],
        };
        final emergency = math.max(
          mapped['Hard Fall'] ?? 0,
          mapped['High-G Vehicle Impact'] ?? 0,
        );
        // Peak gate — browsing must not trigger.
        final gated = peakG >= peakGateG ? emergency : 0.0;
        final top = mapped.entries.reduce((a, b) => a.value >= b.value ? a : b);
        return HarCrashResult(
          label: top.key,
          scores: mapped,
          emergencyProbability: gated,
          source: 'tflite',
        );
      }
    }
    return classifyHeuristic(window, peakG: peakG);
  }

  HarCrashResult classifyHeuristic(List<List<double>> window, {double? peakG}) {
    final peak = peakG ?? window.map(_magG).reduce(math.max);
    final mags = window.map(_magG).toList();
    final mean = mags.reduce((a, b) => a + b) / mags.length;
    var variance = 0.0;
    for (final m in mags) {
      variance += (m - mean) * (m - mean);
    }
    variance /= mags.length;
    final std = math.sqrt(variance);

    // Free-fall then impact signature.
    final minG = mags.reduce(math.min);
    final fallScore = _sigmoid((peak - 2.2) * 4 + (0.6 - minG) * 5);
    final crashScore = _sigmoid((peak - 3.5) * 3 + (std - 0.8) * 2);
    final runScore = _sigmoid((mean - 1.3) * 4 + (std - 0.35) * 3 - (peak - 2.5).abs());
    final walkScore = _sigmoid((1.05 - (mean - 1.0).abs()) * 6 - std * 2);
    final stairsScore = _sigmoid((std - 0.25) * 4 - (peak - 1.8).abs());
    final pursueScore = _sigmoid((mean - 1.5) * 3 + (std - 0.4) * 3);

    final scores = {
      'Walking': walkScore,
      'Running': runScore,
      'Stairs': stairsScore,
      'Hard Fall': peak >= peakGateG ? fallScore : fallScore * 0.2,
      'High-G Vehicle Impact': peak >= peakGateG ? crashScore : crashScore * 0.15,
      'User Pursued/Running': pursueScore,
    };
    final emergency = math.max(scores['Hard Fall']!, scores['High-G Vehicle Impact']!);
    final top = scores.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return HarCrashResult(
      label: top.key,
      scores: scores,
      emergencyProbability: peak >= peakGateG ? emergency : 0,
      source: 'heuristic',
    );
  }

  static double _magG(List<double> row) {
    if (row.length < 3) return 1;
    return math.sqrt(row[0] * row[0] + row[1] * row[1] + row[2] * row[2]);
  }

  static double _sigmoid(double x) => 1 / (1 + math.exp(-x));
}
