import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/logger.dart';
import 'tflite_isolate_runner.dart';

class DisasterVisionResult {
  const DisasterVisionResult({
    required this.depth,
    required this.hazard,
    required this.severity,
    required this.confidence,
    required this.source,
    this.depthScores = const {},
    this.hazardScores = const {},
  });

  /// dry | ankle | knee | waist | impassable
  final String depth;

  /// Waterlogging | Open Manhole | Live Wire | Fallen Tree or Pole | Road Blocked | Other
  final String hazard;
  final int severity;
  final double confidence;
  final String source;
  final Map<String, double> depthScores;
  final Map<String, double> hazardScores;
}

class DisasterVisionClassifier {
  DisasterVisionClassifier._();
  static final DisasterVisionClassifier instance = DisasterVisionClassifier._();

  static const assetModel = 'assets/ml/disaster_vision.tflite';
  static const inputSize = 96;
  static const depthLabels = ['dry', 'ankle', 'knee', 'waist', 'impassable'];
  static const hazardLabels = [
    'Waterlogging',
    'Open Manhole',
    'Live Wire',
    'Fallen Tree or Pole',
    'Road Blocked',
    'Other',
  ];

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
      appLog('DisasterVisionClassifier ready=$_ready');
    } catch (error, stack) {
      _ready = false;
      appLog('DisasterVisionClassifier init failed', error, stack);
    }
  }

  /// [rgb] length should be inputSize*inputSize*3, values in 0..1.
  Future<DisasterVisionResult> classifyRgb(Float32List rgb, {List<String> mlKitLabels = const []}) async {
    if (!_initialized) await init();
    if (_ready && _runner != null && rgb.length >= inputSize * inputSize * 3) {
      final outLen = depthLabels.length + hazardLabels.length;
      final scores = await _runner!.runFlat(
        input: rgb.toList(),
        inputShape: [1, inputSize, inputSize, 3],
        outputLength: outLen,
      );
      if (scores != null && scores.length >= outLen) {
        final depthScores = {
          for (var i = 0; i < depthLabels.length; i++) depthLabels[i]: scores[i],
        };
        final hazardScores = {
          for (var i = 0; i < hazardLabels.length; i++)
            hazardLabels[i]: scores[depthLabels.length + i],
        };
        return _fromScores(depthScores, hazardScores, source: 'tflite');
      }
    }
    return classifyFromLabels(mlKitLabels);
  }

  /// Heuristic triage from ML Kit / filename cues when TFLite is unavailable.
  DisasterVisionResult classifyFromLabels(List<String> labels) {
    final folded = labels.map((l) => l.toLowerCase()).toList();
    bool hasWord(String s) {
      final re = RegExp('\\b${RegExp.escape(s)}\\b', caseSensitive: false);
      return folded.any(re.hasMatch);
    }

    final depthScores = <String, double>{
      'dry': 0.2,
      'ankle': 0.2,
      'knee': 0.2,
      'waist': 0.2,
      'impassable': 0.2,
    };
    final hazardScores = <String, double>{
      for (final h in hazardLabels) h: 0.1,
    };

    if (hasWord('water') ||
        hasWord('flood') ||
        hasWord('river') ||
        hasWord('lake') ||
        hasWord('puddle')) {
      depthScores['ankle'] = 0.35;
      depthScores['knee'] = 0.40;
      depthScores['waist'] = 0.25;
      depthScores['dry'] = 0.05;
      hazardScores['Waterlogging'] = 0.7;
    }
    if (hasWord('boat') || hasWord('swim') || hasWord('submerged')) {
      depthScores['waist'] = 0.55;
      depthScores['impassable'] = 0.35;
      hazardScores['Waterlogging'] = 0.85;
    }
    if (hasWord('manhole') || hasWord('sewer') || hasWord('drain') || hasWord('hole')) {
      hazardScores['Open Manhole'] = 0.8;
    }
    if (hasWord('wire') || hasWord('electric') || hasWord('cable') || hasWord('power')) {
      hazardScores['Live Wire'] = 0.85;
    }
    if (hasWord('tree') ||
        hasWord('wood') ||
        hasWord('branch') ||
        hasWord('pole') ||
        hasWord('debris')) {
      hazardScores['Fallen Tree or Pole'] = 0.75;
    }
    if (hasWord('road') || hasWord('street') || hasWord('asphalt') || hasWord('block')) {
      hazardScores['Road Blocked'] = math.max(hazardScores['Road Blocked']!, 0.4);
    }
    if (hasWord('car') || hasWord('vehicle') || hasWord('traffic')) {
      hazardScores['Road Blocked'] = math.max(hazardScores['Road Blocked']!, 0.45);
    }

    return _fromScores(depthScores, hazardScores, source: 'heuristic');
  }

  DisasterVisionResult _fromScores(
    Map<String, double> depthScores,
    Map<String, double> hazardScores, {
    required String source,
  }) {
    final depth = depthScores.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    final hazard = hazardScores.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    final confidence = math.max(depthScores[depth]!, hazardScores[hazard]!);
    var severity = 3;
    if (hazard == 'Live Wire' || depth == 'impassable' || depth == 'waist') {
      severity = 5;
    } else if (hazard == 'Open Manhole' || depth == 'knee') {
      severity = 4;
    } else if (depth == 'ankle' || hazard == 'Fallen Tree or Pole') {
      severity = 3;
    } else if (depth == 'dry') {
      severity = 2;
    }
    final mappedDepth = depth == 'impassable' ? 'waist' : depth;
    final storeDepth = hazard == 'Waterlogging' || depth != 'dry' ? mappedDepth : depth;
    return DisasterVisionResult(
      depth: storeDepth,
      hazard: hazard,
      severity: severity,
      confidence: confidence,
      source: source,
      depthScores: depthScores,
      hazardScores: hazardScores,
    );
  }

  /// Downsample JPEG/PNG RGB bytes already decoded by caller, or build from grayscale proxy.
  static Float32List rgbFromBytesResized(Uint8List bytes, {int size = inputSize}) {
    // Lightweight placeholder tensor from byte entropy when a full image decode
    // isn't available on this path — vision path prefers ML Kit labels + heuristics.
    final out = Float32List(size * size * 3);
    if (bytes.isEmpty) return out;
    for (var i = 0; i < out.length; i++) {
      out[i] = bytes[i % bytes.length] / 255.0;
    }
    return out;
  }
}
