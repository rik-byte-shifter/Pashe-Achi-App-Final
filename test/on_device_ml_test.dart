import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/services/ai/on_device/acoustic_event_classifier.dart';
import 'package:pashe_achi_app_project/services/ai/on_device/disaster_vision_classifier.dart';
import 'package:pashe_achi_app_project/services/ai/on_device/flood_lstm_predictor.dart';
import 'package:pashe_achi_app_project/services/ai/on_device/har_crash_classifier.dart';
import 'package:pashe_achi_app_project/services/ai/on_device/tflite_isolate_runner.dart';
import 'package:pashe_achi_app_project/services/ai/scam_check_local.dart';

void main() {
  setUp(() {
    onDeviceMlForceHeuristics = true;
  });

  test('acoustic heuristic triggers on loud high-ZCR window', () {
    final window = Float32List(AcousticEventClassifier.windowSamples);
    for (var i = 0; i < window.length; i++) {
      window[i] = (i % 2 == 0 ? 0.9 : -0.9);
    }
    final result = AcousticEventClassifier.instance.classifyHeuristic(window);
    expect(result.source, 'heuristic');
    expect(result.scores.containsKey('Scream'), isTrue);
    expect(result.shouldTrigger, isTrue);
    expect(result.emergencyProbability, greaterThanOrEqualTo(0.52));
  });

  test('disaster vision maps water labels to waterlogging', () {
    final result = DisasterVisionClassifier.instance.classifyFromLabels(
      ['Flood', 'Water', 'Street'],
    );
    expect(result.hazard, 'Waterlogging');
    expect(result.depth, isNot('dry'));
    expect(result.severity, greaterThanOrEqualTo(3));
  });

  test('disaster vision maps wire labels to live wire', () {
    final result = DisasterVisionClassifier.instance.classifyFromLabels(
      ['Electric wire', 'Cable', 'Power'],
    );
    expect(result.hazard, 'Live Wire');
    expect(result.severity, greaterThanOrEqualTo(4));
  });

  test('flood LSTM fusion and bands', () {
    final p = FloodLstmPredictor.heuristicProbability(
      rain3hMm: 40,
      rain6hMm: 70,
      rain12hMm: 100,
      humidityPct: 95,
      elevationM: 6,
    );
    expect(p, greaterThan(0.5));
    final fused = FloodLstmPredictor.fuseScore(apiScore: 70, probability: 0.9);
    expect(fused, inInclusiveRange(70, 100));
    expect(FloodLstmPredictor.bandForScore(90), 'Severe');
    expect(FloodLstmPredictor.bandForScore(70), 'High');
    expect(FloodLstmPredictor.bandForScore(50), 'Moderate');
    expect(FloodLstmPredictor.bandForScore(10), 'Low');
  });

  test('scam local heuristic still flags OTP', () {
    final r = checkScamLocal(
      'Your bKash account will close. Send OTP to 01700000000 now',
    );
    expect(r['verdict'], 'scam');
    expect(r['source'], 'local');
    expect(r['reasons'], isA<List>());
    expect(r['advice'], isNotEmpty);
  });

  test('payment receipt is likely_ok not scam', () {
    final r = checkScamLocal(
      'Payment of Tk 380.00 to Shohoj Limited-1-RM46212 is successful. Balance Tk 39.61. TrxID DK5638S9GW at 05/11/2026 16:10',
    );
    expect(r['verdict'], 'likely_ok');
  });

  test('HAR heuristic gates emergency without peak', () {
    final window = List.generate(
      100,
      (_) => <double>[0.05, 0.02, 1.0, 0.01, 0.01, 0.0],
    );
    final result = HarCrashClassifier.instance.classifyHeuristic(window, peakG: 1.1);
    expect(result.emergencyProbability, 0);
    expect(result.shouldTrigger, isFalse);
  });

  test('HAR heuristic can score hard fall with peak', () {
    final window = List.generate(100, (i) {
      if (i > 40 && i < 50) return <double>[1.2, -1.0, 3.0, 0.5, -0.4, 0.3];
      if (i > 30 && i < 40) return <double>[0.05, 0.05, 0.2, 0, 0, 0];
      return <double>[0.05, 0.02, 1.0, 0.01, 0.01, 0.0];
    });
    final result = HarCrashClassifier.instance.classifyHeuristic(window);
    expect(result.source, 'heuristic');
    expect(result.scores.containsKey('Hard Fall'), isTrue);
  });
}
