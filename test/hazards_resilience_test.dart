import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/geo/hazard_polygon.dart';
import 'package:pashe_achi_app_project/models/hazard_snapshot.dart';
import 'package:pashe_achi_app_project/services/ai/on_device/flood_lstm_predictor.dart';
import 'package:pashe_achi_app_project/services/ai/rules_classifier.dart';
import 'package:pashe_achi_app_project/services/hazards/heat_index.dart';
import 'package:pashe_achi_app_project/services/hazards/resilience_score.dart';
import 'package:pashe_achi_app_project/services/weather/open_meteo_service.dart';

void main() {
  test('heat index bands', () {
    expect(heatBand(25), 'Low');
    expect(heatBand(30), 'Moderate');
    expect(heatBand(35), 'High');
    expect(heatBand(42), 'Severe');
  });

  test('aqi and rain banding', () {
    expect(aqiRiskScore(40), 10);
    expect(aqiRiskScore(180), 70);
    expect(rainRiskScore(next3hMm: 0, next24hMm: 0), 5);
    expect(rainRiskScore(next3hMm: 0.1, next24hMm: 0.2), 5); // trace drizzle
    expect(rainRiskScore(next3hMm: 45, next24hMm: 10), 70); // 15 mm/h heavy
    expect(rainRiskScore(next3hMm: 90, next24hMm: 10), 90); // 30 mm/h extreme
  });

  test('flood heuristic stays low when dry', () {
    final p = FloodLstmPredictor.heuristicProbability(
      rain3hMm: 0.1,
      rain6hMm: 0.2,
      rain12hMm: 0.2,
      humidityPct: 70,
      elevationM: 9,
    );
    expect(p, lessThan(0.1));
  });

  test('open-meteo hour labels', () {
    final times = [
      DateTime(2026, 11, 12, 15),
      DateTime(2026, 11, 12, 16),
      DateTime(2026, 11, 12, 17),
    ];
    expect(OpenMeteoService.hourLabels(times, hours: 3), ['15', '16', '17']);
  });

  test('hazard snapshot totals hourly rain', () {
    final snapshot = HazardSnapshot(
      latitude: 23.8,
      longitude: 90.4,
      components: const [],
      hourlyRainMm: const [0.1, 0.1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      rainSource: 'open-meteo',
      fetchedAt: DateTime(2026, 11, 12, 15, 15),
    );
    expect(snapshot.rainNext12hTotal, closeTo(0.2, 1e-9));
  });

  test('resilience ignores missing sources', () {
    final snapshot = HazardSnapshot(
      latitude: 23.8,
      longitude: 90.4,
      components: [
        HazardComponent(
          id: 'flood',
          label: 'Flood',
          score: 80,
          band: 'High',
          source: 'test',
          kind: 'Forecast',
          detail: 'x',
          fetchedAt: DateTime(2026, 1, 1),
        ),
        HazardComponent(
          id: 'heat',
          label: 'Heat',
          score: -1,
          band: 'insufficient data',
          source: 'test',
          kind: 'Observed',
          detail: 'x',
          fetchedAt: DateTime(2026, 1, 1),
        ),
      ],
      hourlyRainMm: const [],
      fetchedAt: DateTime(2026, 1, 1),
    );
    final result = computeResilience(snapshot, const ResilienceWeights());
    expect(result.score, 80);
    expect(result.used.containsKey('heat'), isFalse);
  });

  test('waterlogging classifier keywords', () {
    final suggestion = classifyAlertText('Heavy জলাবদ্ধতা on the road after rain water');
    expect(suggestion.alertType, 'Waterlogging');
  });

  test('live wire severity floor', () {
    final suggestion = classifyAlertText('Broken live wire sparking on the footpath তার ছিঁড়ে');
    expect(suggestion.alertType, 'Live Wire');
    expect(suggestion.severity >= 4, isTrue);
  });

  test('avoid polygon closed ring', () {
    final ring = circleAvoidPolygon(23.81, 90.41, radiusM: 100);
    expect(ring.length, 9);
    expect(ring.first.latitude, closeTo(ring.last.latitude, 1e-9));
  });

  test('hazard penalty counts crossings', () {
    final penalty = hazardPenalty(
      routePoints: [(lat: 23.81, lng: 90.41), (lat: 23.811, lng: 90.411)],
      hazards: [(lat: 23.8101, lng: 90.4101, radiusM: 120)],
    );
    expect(penalty, greaterThan(0));
  });
}
