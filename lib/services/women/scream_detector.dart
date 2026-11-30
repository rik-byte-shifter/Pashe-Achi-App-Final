import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';

import '../ai/on_device/acoustic_event_classifier.dart';

/// Opt-in multi-class acoustic emergency detection.
/// Audio stays in memory and is discarded. Always requires UI confirm before SOS.
class ScreamDetector {
  ScreamDetector({
    required this.onDetected,
    this.onLevel,
  });

  final void Function() onDetected;
  /// Live mic level 0..1 for UI feedback.
  final void Function(double level, double confidence)? onLevel;

  static const _window = AcousticEventClassifier.windowSamples;
  final _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  final _buffer = <double>[];
  final _recent = <bool>[];
  String _backend = 'heuristic';
  bool _running = false;
  bool _fired = false;
  bool _inferBusy = false;
  DateTime? _cooldownUntil;

  String get backend => _backend;

  void resetTrigger() {
    _fired = false;
    _recent.clear();
    _cooldownUntil = DateTime.now().add(const Duration(seconds: 3));
  }

  Future<bool> start() async {
    final classifier = AcousticEventClassifier.instance;
    await classifier.init();
    _backend = classifier.isReady ? 'tflite' : 'heuristic';

    if (!await _recorder.hasPermission()) return false;
    try {
      await _recorder.stop();
    } catch (_) {}

    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        autoGain: true,
        echoCancel: false,
        noiseSuppress: false,
      ),
    );
    _running = true;
    _fired = false;
    _sub = stream.listen((chunk) {
      if (!_running) return;
      final view = ByteData.sublistView(chunk);
      for (var i = 0; i + 1 < chunk.length; i += 2) {
        _buffer.add(view.getInt16(i, Endian.little) / 32768.0);
      }
      // Live level from latest chunk for UI.
      if (onLevel != null && chunk.length >= 2) {
        var peak = 0.0;
        for (var i = 0; i + 1 < chunk.length; i += 2) {
          peak = math.max(peak, (view.getInt16(i, Endian.little).abs()) / 32768.0);
        }
        onLevel!(peak.clamp(0.0, 1.0), 0);
      }
      while (_buffer.length >= _window) {
        final window = Float32List.fromList(_buffer.sublist(0, _window));
        // Hop 50% for faster response.
        _buffer.removeRange(0, _window ~/ 2);
        if (!_inferBusy) {
          _inferBusy = true;
          // ignore: discarded_futures
          _infer(window).whenComplete(() => _inferBusy = false);
        }
      }
    }, onError: (_) {});
    return true;
  }

  Future<void> _infer(Float32List window) async {
    if (!_running || _fired) return;
    final now = DateTime.now();
    if (_cooldownUntil != null && now.isBefore(_cooldownUntil!)) return;

    final result = await AcousticEventClassifier.instance.classify(window);
    if (!_running || _fired) return;
    _backend = result.source;
    onLevel?.call(result.rms.clamp(0.0, 1.0), result.emergencyProbability);

    final hit = result.shouldTrigger;
    _recent.add(hit);
    if (_recent.length > 3) _recent.removeAt(0);

    final hits = _recent.where((v) => v).length;
    // Trigger on 2/3 windows, or one loud shout/emergency hit.
    final strong = result.emergencyProbability >= 0.56 || result.rms >= 0.04;
    if (hits >= 2 || (hit && strong)) {
      _recent.clear();
      _fired = true;
      _cooldownUntil = now.add(const Duration(seconds: 4));
      onDetected();
      // Allow re-arm after dialog finishes / user cancels.
      Future<void>.delayed(const Duration(seconds: 12), () {
        _fired = false;
      });
    }
  }

  Future<void> stop() async {
    _running = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    _buffer.clear();
    _recent.clear();
    _inferBusy = false;
  }
}
