import 'dart:async';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';
import 'package:tflite_flutter/tflite_flutter.dart'
    if (dart.library.js_interop) 'on_device/tflite_web_stub.dart';

import '../../core/logger.dart';
import 'fall_detect.dart';
import 'on_device/har_crash_classifier.dart';

/// Fall / crash detection for stealth "Are you OK?".
///
/// Uses:
/// 1. Physics: free-fall → impact → stillness
/// 2. Dataset TFLite `gesture.tflite` (gated by peak-G)
/// 3. Multi-class `har_crash.tflite` / heuristic HAR (fall + vehicle impact)
///
/// Triple-shake SOS stays on [ShakeDetector] in [StealthSosService], never the model.
class GestureSosService {
  GestureSosService({required this.onSos, this.onFall});

  final void Function() onSos;
  /// kind: `fall` | `crash`
  final void Function(String kind)? onFall;

  static const labels = ['other', 'run', 'fall'];
  static const win = 100;
  static const fallIndex = 2;
  static const tfliteFallThreshold = 0.85;
  static const tflitePeakGateG = 2.2;

  static const shakePeakG = 2.2;
  static const shakeMinPeaks = 5;
  static const shakeMinGapSamples = 8;

  Interpreter? _model;
  StreamSubscription<AccelerometerEvent>? _accSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  List<double> _acc = [0, 0, 9.81];
  List<double> _gyro = [0, 0, 0];
  final List<List<double>> _buf = [];
  final PhysicsFallMonitor _physics = PhysicsFallMonitor();
  Timer? _tick;
  int _sinceInfer = 0;
  DateTime? _suppressUntil;
  bool _starting = false;
  bool _running = false;
  bool _modelReady = false;
  bool _harInferBusy = false;

  void suppressFor(Duration duration) {
    _suppressUntil = DateTime.now().add(duration);
    _physics.reset();
    _buf.clear();
    _sinceInfer = 0;
  }

  void clearSuppress() => _suppressUntil = null;

  bool get isRunning => _running;

  Future<bool> start() async {
    if (_running) return true;
    if (_starting) return false;
    _starting = true;
    try {
      try {
        _model ??= await Interpreter.fromAsset('assets/ml/gesture.tflite');
        _modelReady = true;
        appLog('gesture.tflite loaded for gated fall assist');
      } catch (error, stack) {
        _modelReady = false;
        appLog('gesture.tflite missing/failed — physics-only fall', error, stack);
      }
      // Warm HAR classifier (TFLite or heuristic).
      await HarCrashClassifier.instance.init();

      _accSub?.cancel();
      _gyroSub?.cancel();
      _tick?.cancel();
      _physics.reset();
      _buf.clear();

      _accSub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .listen((e) => _acc = [e.x, e.y, e.z]);
      _gyroSub = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
          .listen((e) => _gyro = [e.x, e.y, e.z]);
      _tick = Timer.periodic(const Duration(milliseconds: 20), (_) => _onSample());
      _running = true;
      appLog(
        'GestureSosService started (physics + gated TFLite=$_modelReady '
        'har=${HarCrashClassifier.instance.isReady})',
      );
      return true;
    } catch (error, stack) {
      appLog('GestureSosService start failed', error, stack);
      _running = false;
      return false;
    } finally {
      _starting = false;
    }
  }

  void stop() {
    _accSub?.cancel();
    _gyroSub?.cancel();
    _tick?.cancel();
    _accSub = null;
    _gyroSub = null;
    _tick = null;
    _physics.reset();
    _buf.clear();
    _suppressUntil = null;
    _running = false;
    _starting = false;
  }

  static bool looksLikeIntentionalShake(List<List<double>> window) {
    if (window.length < win) return false;
    var peaks = 0;
    var lastPeak = -shakeMinGapSamples;
    for (var i = 1; i < window.length - 1; i++) {
      final m0 = _magG(window[i - 1]);
      final m1 = _magG(window[i]);
      final m2 = _magG(window[i + 1]);
      if (m1 >= shakePeakG && m1 >= m0 && m1 >= m2 && i - lastPeak >= shakeMinGapSamples) {
        peaks++;
        lastPeak = i;
      }
    }
    return peaks >= shakeMinPeaks;
  }

  static double _magG(List<double> row) {
    final x = row[0];
    final y = row[1];
    final z = row[2];
    return math.sqrt(x * x + y * y + z * z);
  }

  void _onSample() {
    if (!_running) return;
    final now = DateTime.now();
    if (_suppressUntil != null && now.isBefore(_suppressUntil!)) return;

    // 1) Physics path — dataset-independent, matches real phone drops.
    if (_physics.onAccelerometer(_acc[0], _acc[1], _acc[2])) {
      _fire('fall', 'physics');
      return;
    }

    final row = [
      _acc[0] / 9.81,
      _acc[1] / 9.81,
      _acc[2] / 9.81,
      _gyro[0] / 5.0,
      _gyro[1] / 5.0,
      _gyro[2] / 5.0,
    ];
    _buf.add(row);
    if (_buf.length > win) _buf.removeAt(0);
    if (_buf.length < win || ++_sinceInfer < 25) {
      return;
    }
    _sinceInfer = 0;

    if (looksLikeIntentionalShake(_buf)) return;

    final peakG = _buf.map(_magG).reduce(math.max);
    if (peakG < tflitePeakGateG) return;

    // 2) Legacy 3-class gesture.tflite
    if (_modelReady && _model != null) {
      final input = [_buf.map((r) => List<double>.from(r)).toList()];
      final output = [List<double>.filled(labels.length, 0)];
      try {
        _model!.run(input, output);
        final fallProb = output[0][fallIndex];
        if (fallProb > tfliteFallThreshold) {
          _fire('fall', 'gesture.tflite p=${fallProb.toStringAsFixed(2)} peak=$peakG');
          return;
        }
      } catch (error, stack) {
        appLog('gesture infer failed', error, stack);
      }
    }

    // 3) Multi-class HAR / crash classifier (async, non-blocking).
    if (!_harInferBusy) {
      _harInferBusy = true;
      final snapshot = _buf.map((r) => List<double>.from(r)).toList();
      // ignore: discarded_futures
      HarCrashClassifier.instance.classify(snapshot).then((result) {
        _harInferBusy = false;
        if (!_running) return;
        if (_suppressUntil != null && DateTime.now().isBefore(_suppressUntil!)) return;
        if (!result.shouldTrigger) return;
        final kind = (result.scores['High-G Vehicle Impact'] ?? 0) >=
                (result.scores['Hard Fall'] ?? 0)
            ? 'crash'
            : 'fall';
        _fire(kind, 'har ${result.source} ${result.label} p=${result.emergencyProbability.toStringAsFixed(2)}');
      }).catchError((Object error, StackTrace stack) {
        _harInferBusy = false;
        appLog('HAR infer failed', error, stack);
      });
    }
  }

  void _fire(String kind, String reason) {
    suppressFor(const Duration(seconds: 10));
    appLog('Motion emergency ($kind / $reason) → Are you OK?');
    onFall?.call(kind);
  }
}
