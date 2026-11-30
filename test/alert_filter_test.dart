import 'package:pashe_achi_app_project/core/models/geo_types.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/geo/alert_filter.dart';
import 'package:pashe_achi_app_project/models/danger_alert.dart';
import 'package:pashe_achi_app_project/models/report_model.dart';

DangerAlert _alert({
  String id = 'a',
  int severity = 3,
  bool isActive = true,
  DateTime? at,
  double lat = 23.8103,
  double lng = 90.4125,
}) {
  return DangerAlert(
    id: id,
    userId: 'u',
    userName: 'Tester',
    title: 'Title',
    description: 'Description',
    location: GeoPoint(lat, lng),
    locationName: 'Dhaka',
    timestamp: Timestamp.fromDate(at ?? DateTime.utc(2026, 1, 2, 12)),
    alertType: 'Other',
    severity: severity,
    isActive: isActive,
  );
}

void main() {
  final now = DateTime.utc(2026, 1, 2, 18);

  test('keeps only alerts at or above the minimum severity and inside the radius', () {
    final alerts = [
      _alert(id: 'near-high', severity: 4),
      _alert(id: 'near-low', severity: 2),
      _alert(id: 'far', severity: 5, lat: 24.3745, lng: 88.6042),
      _alert(id: 'resolved', severity: 5, isActive: false),
    ];

    final filtered = filterAlerts(
      alerts: alerts,
      minSeverity: 3,
      unresolvedOnly: true,
      timeFilter: 'all',
      now: now,
      centerLat: 23.8103,
      centerLng: 90.4125,
      radiusKm: 5,
    );

    expect(filtered.map((alert) => alert.id), ['near-high']);
  });

  test('drops alerts older than the selected window', () {
    final filtered = filterAlerts(
      alerts: [
        _alert(id: 'fresh', at: DateTime.utc(2026, 1, 2, 10)),
        _alert(id: 'old', at: DateTime.utc(2025, 12, 1)),
      ],
      minSeverity: 1,
      unresolvedOnly: false,
      timeFilter: '24h',
      now: now,
      radiusKm: 100,
    );
    expect(filtered.map((alert) => alert.id), ['fresh']);
  });

  test('parses danger alerts and reports when optional fields are missing', () {
    final alert = DangerAlert.fromMap('id-1', {
      'title': 'Fire',
      'severity': 4,
    });
    expect(alert.userName, 'Anonymous');
    expect(alert.alertType, 'Other');
    expect(alert.geohash, isNull);
    expect(alert.isActive, isTrue);
    expect(alert.location.latitude, 0);

    final report = ReportModel.fromMap('id-2', {});
    expect(report.status, 'pending');
    expect(report.userName, 'Anonymous');
    expect(report.category, isNull);
  });
}
