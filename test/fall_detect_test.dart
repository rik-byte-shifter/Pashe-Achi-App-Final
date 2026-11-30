import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/services/ai/fall_detect.dart';

void main() {
  test('nextFallPhase follows free-fall → impact → stillness', () {
    expect(
      nextFallPhase(FallPhase.idle, const FallReading(magnitudeG: 0.2, stillForSeconds: 0)),
      FallPhase.falling,
    );
    expect(
      nextFallPhase(
        FallPhase.falling,
        const FallReading(magnitudeG: 2.2, stillForSeconds: 0, freeFallSeconds: 0.12),
      ),
      FallPhase.impact,
    );
    expect(
      nextFallPhase(
        FallPhase.impact,
        const FallReading(magnitudeG: 1.0, stillForSeconds: 1.2, freeFallSeconds: 0),
      ),
      FallPhase.askIfOk,
    );
  });

  test('brief low-g without free-fall duration does not impact', () {
    expect(
      nextFallPhase(
        FallPhase.falling,
        const FallReading(magnitudeG: 3.2, stillForSeconds: 0, freeFallSeconds: 0.05),
      ),
      FallPhase.falling,
    );
  });

  test('normal 1g browsing does not leave idle', () {
    var phase = FallPhase.idle;
    phase = nextFallPhase(phase, const FallReading(magnitudeG: 1.0, stillForSeconds: 0));
    expect(phase, FallPhase.idle);
    phase = nextFallPhase(phase, const FallReading(magnitudeG: 1.2, stillForSeconds: 0));
    expect(phase, FallPhase.idle);
  });

  test('PhysicsFallMonitor fires on drop signature and ignores browsing', () {
    var t = DateTime.utc(2026, 1, 1);
    final monitor = PhysicsFallMonitor(clock: () => t);

    void step(double ms) => t = t.add(Duration(milliseconds: ms.round()));

    // Browsing at ~1g — must never fire.
    for (var i = 0; i < 80; i++) {
      expect(monitor.onAccelerometer(0, 0, 9.81), isFalse);
      step(20);
    }
    expect(monitor.phase, FallPhase.idle);

    // Free-fall ~0.2g for 120ms+.
    for (var i = 0; i < 10; i++) {
      expect(monitor.onAccelerometer(0.4, 0.4, 0.4), isFalse);
      step(20);
    }
    expect(monitor.phase, FallPhase.falling);

    // Impact (soft-bed friendly ~2.2g+).
    expect(monitor.onAccelerometer(0, 0, 25), isFalse);
    step(20);
    expect(monitor.phase, FallPhase.impact);

    // Stillness for 1.2+ seconds at ~1g.
    var fired = false;
    for (var i = 0; i < 120; i++) {
      if (monitor.onAccelerometer(0.05, 0.05, 9.75)) {
        fired = true;
        break;
      }
      step(20);
    }
    expect(fired, isTrue);
  });
}
