import '../../models/danger_alert.dart';
import 'haversine.dart';

/// Pure filter used by the map. Extracted so it can be unit tested
/// without building the map widget.
List<DangerAlert> filterAlerts({
  required List<DangerAlert> alerts,
  required int minSeverity,
  required bool unresolvedOnly,
  required String timeFilter,
  required DateTime now,
  double? centerLat,
  double? centerLng,
  required double radiusKm,
}) {
  return alerts.where((alert) {
    if (alert.severity < minSeverity) return false;
    if (unresolvedOnly && !alert.isActive) return false;

    if (timeFilter != 'all') {
      final diff = now.difference(alert.timestamp.toDate());
      if (timeFilter == '24h' && diff.inHours > 24) return false;
      if (timeFilter == '7d' && diff.inDays > 7) return false;
      if (timeFilter == '30d' && diff.inDays > 30) return false;
    }

    if (centerLat != null && centerLng != null && radiusKm < 50) {
      final km = haversineKm(
        centerLat,
        centerLng,
        alert.location.latitude,
        alert.location.longitude,
      );
      // Keep labeled Sample alerts within a slightly wider ring so the booth
      // map always shows proxy pins around the user.
      final limit = alert.isDemo ? (radiusKm < 8 ? 8.0 : radiusKm) : radiusKm;
      if (km > limit) return false;
    }
    return true;
  }).toList();
}
