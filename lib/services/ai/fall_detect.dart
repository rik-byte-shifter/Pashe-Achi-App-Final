import 'dart:math' as math;

/// Free-fall, hard impact, then brief stillness. Assistive only — not a medical device.
class FallReading {
  const FallReading({
    required this.magnitudeG,
    required this.stillForSeconds,
    this.freeFallSeconds = 0,
  });

  final double magnitudeG;
  final double stillForSeconds;
  final double freeFallSeconds;
}

enum FallPhase { idle, falling, impact, askIfOk }

/// Soft phone-drop friendly: short weightlessness, moderate impact, ~1.2s still.
/// Normal scrolling stays near 1g and never completes this path.
FallPhase nextFallPhase(FallPhase current, FallReading reading) {
  const freeFallMaxG = 0.60;
  const impactMinG = 2.0;
  const normalLow = 0.70;
  const normalHigh = 1.50;
  const minFreeFallS = 0.10;
  const minStillS = 1.2;

  if (reading.magnitudeG < freeFallMaxG) {
    return FallPhase.falling;
  }

  if (current == FallPhase.falling) {
    if (reading.freeFallSeconds >= minFreeFallS && reading.magnitudeG >= impactMinG) {
      return FallPhase.impact;
    }
    if (reading.magnitudeG >= normalLow && reading.magnitudeG <= normalHigh) {
      return FallPhase.idle;
    }
  }

  if (current == FallPhase.impact && reading.stillForSeconds >= minStillS) {
    return FallPhase.askIfOk;
  }

  return current;
}

/// Stateful IMU fall monitor. Feed accelerometer samples in m/s².
class PhysicsFallMonitor {
  PhysicsFallMonitor({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  FallPhase phase = FallPhase.idle;
  double _freeFallSeconds = 0;
  double _stillSeconds = 0;
  DateTime? _lastSampleAt;
  final List<double> _window = [];
  static const _windowSize = 40;
  static const _stillStdMax = 0.18;
  static const _stillMeanMin = 0.60;
  static const _stillMeanMax = 1.45;

  /// Recent peak g — used to gate the dataset TFLite model.
  double recentPeakG = 1.0;

  void reset() {
    phase = FallPhase.idle;
    _freeFallSeconds = 0;
    _stillSeconds = 0;
    _lastSampleAt = null;
    _window.clear();
    recentPeakG = 1.0;
  }

  /// Returns true once when a full fall signature is confirmed.
  bool onAccelerometer(double x, double y, double z) {
    final now = _clock();
    final dt = _lastSampleAt == null
        ? 0.02
        : (now.difference(_lastSampleAt!).inMilliseconds.clamp(5, 100) / 1000.0);
    _lastSampleAt = now;

    final magnitudeG = math.sqrt(x * x + y * y + z * z) / 9.81;
    _window.add(magnitudeG);
    if (_window.length > _windowSize) _window.removeAt(0);
    recentPeakG = _window.isEmpty ? magnitudeG : _window.reduce(math.max);

    if (magnitudeG < 0.60) {
      _freeFallSeconds += dt;
    } else if (phase != FallPhase.falling) {
      _freeFallSeconds = 0;
    }

    if (phase == FallPhase.impact) {
      if (_isStill()) {
        _stillSeconds += dt;
      } else {
        _stillSeconds = 0;
      }
      if (_stillSeconds == 0 && _window.length >= _windowSize && _mean(_window) > 1.8) {
        reset();
        return false;
      }
    } else {
      _stillSeconds = 0;
    }

    final reading = FallReading(
      magnitudeG: magnitudeG,
      stillForSeconds: _stillSeconds,
      freeFallSeconds: _freeFallSeconds,
    );
    final next = nextFallPhase(phase, reading);

    if (next == FallPhase.askIfOk) {
      reset();
      return true;
    }

    if (next == FallPhase.idle && phase != FallPhase.idle) {
      _freeFallSeconds = 0;
      _stillSeconds = 0;
      _window.clear();
    }
    if (next == FallPhase.impact && phase != FallPhase.impact) {
      _stillSeconds = 0;
      _window
        ..clear()
        ..add(magnitudeG.clamp(0.8, 1.2));
    }
    phase = next;
    return false;
  }

  bool _isStill() {
    if (_window.length < 15) return false;
    final mean = _mean(_window);
    if (mean < _stillMeanMin || mean > _stillMeanMax) return false;
    var acc = 0.0;
    for (final v in _window) {
      final d = v - mean;
      acc += d * d;
    }
    final std = math.sqrt(acc / _window.length);
    return std <= _stillStdMax;
  }

  double _mean(List<double> values) {
    var s = 0.0;
    for (final v in values) {
      s += v;
    }
    return s / values.length;
  }
}
