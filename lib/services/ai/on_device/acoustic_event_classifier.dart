import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart'
    if (dart.library.js_interop) 'tflite_web_stub.dart';

import '../../../core/logger.dart';
import 'tflite_isolate_runner.dart';

/// Multi-class emergency acoustic events from 16 kHz PCM windows.
///
/// Stack:
/// 1) Fast loudness heuristic (always)
/// 2) YAMNet (AudioSet-trained) when asset present
/// 3) ESC-50 companion 1D-CNN when asset present
class AcousticEventResult {
  const AcousticEventResult({
    required this.scores,
    required this.source,
    required this.emergencyProbability,
    required this.topLabel,
    this.rms = 0,
  });

  final Map<String, double> scores;
  final String source; // tflite | heuristic | hybrid | esc50
  final double emergencyProbability;
  final String topLabel;
  final double rms;

  bool get shouldTrigger =>
      emergencyProbability >= AcousticEventClassifier.triggerThreshold;
}

class AcousticEventClassifier {
  AcousticEventClassifier._();
  static final AcousticEventClassifier instance = AcousticEventClassifier._();

  static const triggerThreshold = 0.45;
  static const windowSamples = 15600;
  static const escSamples = 16000;
  static const assetModel = 'assets/ml/yamnet.tflite';
  static const assetLabels = 'assets/ml/yamnet_class_map.csv';
  static const assetEsc50 = 'assets/ml/acoustic_esc50.tflite';

  static const labels = <String>[
    'Scream',
    'Shout',
    'Glass Break',
    'Gunshot',
    'Vehicle Crash',
    'Siren',
  ];

  static const _escLabels = <String>[
    'Scream',
    'Shout',
    'Glass Break',
    'Gunshot',
    'Vehicle Crash',
    'Siren',
    'Other',
  ];

  static const _aliasToCanonical = <String, String>{
    'Screaming': 'Scream',
    'Scream': 'Scream',
    'Shout': 'Shout',
    'Yell': 'Shout',
    'Children screaming': 'Scream',
    'Wail, moan': 'Scream',
    'Glass': 'Glass Break',
    'Glass break': 'Glass Break',
    'Chink, clink': 'Glass Break',
    'Shatter': 'Glass Break',
    'Gunshot, gunfire': 'Gunshot',
    'Gunshot': 'Gunshot',
    'Explosion': 'Gunshot',
    'Boom': 'Gunshot',
    'Vehicle horn, car horn, honking': 'Vehicle Crash',
    'Car crashing': 'Vehicle Crash',
    'Smash, crash': 'Vehicle Crash',
    'Skidding': 'Vehicle Crash',
    'Tire squeal': 'Vehicle Crash',
    'Siren': 'Siren',
    'Emergency vehicle': 'Siren',
    'Ambulance (siren)': 'Siren',
    'Police car (siren)': 'Siren',
    'Fire engine, fire truck (siren)': 'Siren',
  };

  Interpreter? _interpreter;
  Interpreter? _esc50;
  List<String> _classNames = const [];
  Map<String, List<int>> _indexes = {};
  bool _ready = false;
  bool _escReady = false;
  bool _initialized = false;
  bool _inferBusy = false;

  bool get isReady => _ready || _escReady;

  Future<void> init() async {
    if (_initialized || onDeviceMlForceHeuristics) {
      _initialized = true;
      return;
    }
    _initialized = true;
    try {
      _interpreter = await Interpreter.fromAsset(assetModel);
      final csv = await rootBundle.loadString(assetLabels);
      _classNames = [
        for (final line in csv.split('\n').skip(1))
          if (line.trim().isNotEmpty)
            line.split(',').sublist(2).join(',').replaceAll('"', '').trim(),
      ];
      _indexes = {for (final label in labels) label: <int>[]};
      for (var i = 0; i < _classNames.length; i++) {
        final canonical = _aliasToCanonical[_classNames[i]];
        if (canonical != null) {
          _indexes[canonical]!.add(i);
        }
      }
      _ready = _indexes.values.any((v) => v.isNotEmpty);
      appLog('YAMNet ready=$_ready classes=${_classNames.length}');
    } catch (error, stack) {
      _ready = false;
      _interpreter = null;
      appLog('YAMNet init failed — continuing with ESC-50/heuristic', error, stack);
    }

    try {
      _esc50 = await Interpreter.fromAsset(assetEsc50);
      _escReady = true;
      appLog('ESC-50 acoustic companion ready');
    } catch (error, stack) {
      _escReady = false;
      _esc50 = null;
      appLog('ESC-50 acoustic companion missing', error, stack);
    }
  }

  Future<AcousticEventResult> classify(Float32List window) async {
    if (!_initialized) await init();
    final heuristic = classifyHeuristic(window);

    // Fast path: loud scream/shout on phone mic is enough.
    if (heuristic.shouldTrigger) {
      return heuristic;
    }

    if (_inferBusy) return heuristic;
    _inferBusy = true;
    try {
      final mapped = <String, double>{for (final label in labels) label: 0.0};
      var source = heuristic.source;
      var usedModel = false;

      if (_ready && _interpreter != null) {
        final outputLen = math.max(_classNames.length, 521);
        final output = [List<double>.filled(outputLen, 0)];
        _interpreter!.run(window, output);
        final scores = output[0];
        for (final entry in _indexes.entries) {
          var best = 0.0;
          for (final idx in entry.value) {
            if (idx < scores.length) best = math.max(best, scores[idx]);
          }
          mapped[entry.key] = best;
        }
        usedModel = true;
        source = 'hybrid';
      }

      if (_escReady && _esc50 != null) {
        final escIn = _centerCropOrPad(window, escSamples);
        final input = [
          [for (final s in escIn) [s]],
        ];
        final output = [List<double>.filled(_escLabels.length, 0)];
        try {
          _esc50!.run(input, output);
          final scores = output[0];
          for (var i = 0; i < labels.length && i < scores.length; i++) {
            mapped[labels[i]] = math.max(mapped[labels[i]] ?? 0, scores[i]);
          }
          usedModel = true;
          source = source == 'hybrid' ? 'hybrid' : 'esc50';
        } catch (error, stack) {
          appLog('ESC-50 infer failed', error, stack);
        }
      }

      if (!usedModel) return heuristic;

      final emergency = [
        mapped['Scream'] ?? 0,
        mapped['Shout'] ?? 0,
        mapped['Gunshot'] ?? 0,
        mapped['Vehicle Crash'] ?? 0,
        mapped['Glass Break'] ?? 0,
      ].reduce(math.max);
      final blended = math.max(emergency, heuristic.emergencyProbability);
      final top = mapped.entries.reduce((a, b) => a.value >= b.value ? a : b);
      return AcousticEventResult(
        scores: mapped,
        source: source,
        emergencyProbability: blended,
        topLabel: top.key,
        rms: heuristic.rms,
      );
    } catch (error, stack) {
      appLog('Acoustic infer failed', error, stack);
      return heuristic;
    } finally {
      _inferBusy = false;
    }
  }

  static Float32List _centerCropOrPad(Float32List window, int n) {
    if (window.length == n) return window;
    if (window.length > n) {
      final start = (window.length - n) ~/ 2;
      return Float32List.fromList(window.sublist(start, start + n));
    }
    final out = Float32List(n);
    out.setAll(0, window);
    return out;
  }

  AcousticEventResult classifyHeuristic(Float32List window) {
    if (window.isEmpty) {
      return const AcousticEventResult(
        scores: {
          'Scream': 0,
          'Shout': 0,
          'Glass Break': 0,
          'Gunshot': 0,
          'Vehicle Crash': 0,
          'Siren': 0,
        },
        source: 'heuristic',
        emergencyProbability: 0,
        topLabel: 'Scream',
      );
    }
    var sumSq = 0.0;
    var absSum = 0.0;
    var zeroX = 0;
    var peak = 0.0;
    for (var i = 0; i < window.length; i++) {
      final s = window[i];
      sumSq += s * s;
      absSum += s.abs();
      peak = math.max(peak, s.abs());
      if (i > 0 && (window[i - 1] >= 0) != (s >= 0)) zeroX++;
    }
    final rms = math.sqrt(sumSq / window.length);
    final zcr = zeroX / window.length;
    final meanAbs = absSum / window.length;

    final scream = _sigmoid((rms - 0.045) * 28 + (zcr - 0.04) * 12 + (peak - 0.25) * 6);
    final shout = _sigmoid((rms - 0.035) * 24 + (zcr - 0.03) * 8 + (peak - 0.2) * 5);
    final glass = _sigmoid((zcr - 0.12) * 10 + (peak - 0.3) * 4);
    final gunshot = _sigmoid((peak - 0.55) * 14 + (rms - 0.12) * 8 - zcr * 3);
    final crash = _sigmoid((rms - 0.10) * 12 + (meanAbs - 0.08) * 8);
    final siren = _sigmoid((zcr - 0.10) * 6 - (rms - 0.06).abs() * 4);

    final scores = {
      'Scream': scream,
      'Shout': shout,
      'Glass Break': glass,
      'Gunshot': gunshot,
      'Vehicle Crash': crash,
      'Siren': siren,
    };
    final emergency = [scream, shout, gunshot, crash].reduce(math.max);
    final forced = (rms >= 0.035 && peak >= 0.18) ? math.max(emergency, 0.62) : emergency;
    final top = scores.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return AcousticEventResult(
      scores: scores,
      source: 'heuristic',
      emergencyProbability: forced.clamp(0.0, 1.0),
      topLabel: top.key,
      rms: rms,
    );
  }

  void close() {
    _interpreter?.close();
    _esc50?.close();
    _interpreter = null;
    _esc50 = null;
    _ready = false;
    _escReady = false;
  }

  static double _sigmoid(double x) => 1 / (1 + math.exp(-x));
}
