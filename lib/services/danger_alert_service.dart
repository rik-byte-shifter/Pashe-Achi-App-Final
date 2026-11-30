import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/di/backend_locator.dart';
import '../core/geo/haversine.dart';
import '../core/logger.dart';
import '../core/models/geo_types.dart';
import '../models/danger_alert.dart';
import 'synthetic_data_service.dart';

class DangerAlertService {
  final _auth = BackendLocator.instance.authRepository;
  final _repo = BackendLocator.instance.alertRepository;
  final _client = BackendLocator.instance.apiClient;

  static const Map<String, int> _depthMap = {
    'dry': 0,
    'ankle': 1,
    'knee': 2,
    'waist': 3,
    'impassable': 4,
  };

  Future<String> createDangerAlert({
    required String title,
    required String description,
    required GeoPoint location,
    required String locationName,
    required String alertType,
    required int severity,
    String? imageUrl,
    String? depth,
    bool fanOutToNearby = true,
    bool anonymous = false,
  }) async {
    if (_auth.currentUser == null) {
      throw Exception('User not authenticated');
    }
    if (anonymous) {
      final prefs = await SharedPreferences.getInstance();
      final day = DateTime.now().toIso8601String().substring(0, 10);
      final countKey = 'anon_alerts_$day';
      final count = prefs.getInt(countKey) ?? 0;
      if (count >= 5) {
        throw Exception('Daily anonymous report limit reached');
      }
      await prefs.setInt(countKey, count + 1);
    }

    final created = await _repo.createAlert({
      'alert_type': alertType,
      'title': title,
      'description': description,
      'latitude': location.latitude,
      'longitude': location.longitude,
      'location_name': locationName,
      'severity': severity,
      if (depth != null && alertType == 'Waterlogging')
        'water_depth_level': _depthMap[depth] ?? 1,
      'is_anonymous': anonymous,
    });
    return created['id'].toString();
  }

  Future<void> reportAlert(String alertId) async {
    if (_auth.currentUser == null) return;
    await _client.post<Map<String, dynamic>>(
      '/alerts/$alertId/report',
      data: {'reason': 'Reported by user'},
    );
  }

  static List<DangerAlert> get kDefaultSeedAlerts =>
      SyntheticDataService.instance.getDefaultSeedAlerts();

  static bool get _allowDemoSamples => SyntheticDataService.allowSamples;

  Stream<List<DangerAlert>> getAlerts({bool includeResolved = false}) async* {
    final merged = <String, DangerAlert>{};
    try {
      final rows = await _repo.fetchNearbyAlerts(lat: 23.8103, lng: 90.4125, radiusKm: 100.0);
      for (final r in rows) {
        final alert = DangerAlert.fromMap(r['id'].toString(), r);
        if (includeResolved || alert.isActive) {
          merged[alert.id] = alert;
        }
      }
    } catch (error, stack) {
      appLog('Alerts fetch failed; using demo fallback if enabled', error, stack);
    }
    if (_allowDemoSamples) {
      for (final seed in kDefaultSeedAlerts) {
        merged.putIfAbsent(seed.id, () => seed);
      }
    }
    final list = merged.values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    yield list;
  }

  Stream<List<DangerAlert>> getActiveAlerts() => getAlerts(includeResolved: false);

  Stream<List<DangerAlert>> getNearbyAlerts(GeoPoint center, {double radiusKm = 5}) async* {
    final byId = <String, DangerAlert>{};
    try {
      final rows = await _repo.fetchNearbyAlerts(
        lat: center.latitude,
        lng: center.longitude,
        radiusKm: radiusKm,
      );
      for (final r in rows) {
        final a = DangerAlert.fromMap(r['id'].toString(), r);
        byId[a.id] = a;
      }
    } catch (_) {}
    if (_allowDemoSamples) {
      for (final seed in SyntheticDataService.instance
          .getSyntheticAlerts(center.latitude, center.longitude)) {
        if (haversineKm(center.latitude, center.longitude, seed.location.latitude, seed.location.longitude) <=
            radiusKm) {
          byId.putIfAbsent(seed.id, () => seed);
        }
      }
    }
    final nearby = byId.values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    yield nearby;
  }

  Stream<List<DangerAlert>> getUserAlerts() async* {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not authenticated');
    final all = await getAlerts(includeResolved: true).first;
    yield all.where((a) => a.userId == user.id).toList();
  }

  Future<void> updateAlert(String alertId, Map<String, dynamic> data) async {
    if (data['isActive'] == false) {
      await _repo.voteAlert(alertId: alertId, choice: 'resolved');
    }
  }

  Future<void> deleteAlert(String alertId) async {
    await _client.delete<Map<String, dynamic>>('/alerts/$alertId');
  }
}
