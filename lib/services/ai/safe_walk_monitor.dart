import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum WalkAnomaly { offRoute, stopped, tooSlow }

class SafeWalkMonitor {
  SafeWalkMonitor({
    required this.route,
    required this.expectedSeconds,
    required this.onAnomaly,
    this.onPosition,
    this.offRouteMeters = 150,
    this.stopSeconds = 180,
  });

  final List<LatLng> route;
  final double expectedSeconds;
  final void Function(WalkAnomaly reason) onAnomaly;
  final void Function(LatLng point, {required bool onRoute, required double remainingM, required int etaSeconds})? onPosition;
  final double offRouteMeters;
  final int stopSeconds;

  StreamSubscription<Position>? _sub;
  Timer? _timer;
  final DateTime _started = DateTime.now();
  DateTime _lastMoved = DateTime.now();
  Position? _last;
  bool _fired = false;
  bool _active = false;

  bool get isActive => _active;
  LatLng? get lastPoint =>
      _last == null ? null : LatLng(_last!.latitude, _last!.longitude);

  void start() {
    _active = true;
    _fired = false;
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5),
    ).listen(_onPos);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_fired || !_active) return;
      if (DateTime.now().difference(_lastMoved).inSeconds > stopSeconds) {
        _fire(WalkAnomaly.stopped);
      }
      if (DateTime.now().difference(_started).inSeconds > expectedSeconds * 1.5) {
        _fire(WalkAnomaly.tooSlow);
      }
    });
  }

  void _onPos(Position position) {
    if (!_active) return;
    if (_last == null ||
        Geolocator.distanceBetween(
              _last!.latitude,
              _last!.longitude,
              position.latitude,
              position.longitude,
            ) >
            8) {
      _lastMoved = DateTime.now();
    }
    _last = position;
    final point = LatLng(position.latitude, position.longitude);
    final distToRoute = _distanceToRoute(point);
    final onRoute = distToRoute <= offRouteMeters;
    final remaining = _remainingDistanceM(point);
    final elapsed = DateTime.now().difference(_started).inSeconds;
    final progress = expectedSeconds <= 0 ? 0.0 : (elapsed / expectedSeconds).clamp(0.0, 1.0);
    final eta = ((expectedSeconds * (1 - progress)).round()).clamp(0, expectedSeconds.round());
    onPosition?.call(point, onRoute: onRoute, remainingM: remaining, etaSeconds: eta);
    if (!onRoute) {
      _fire(WalkAnomaly.offRoute);
    }
  }

  void _fire(WalkAnomaly anomaly) {
    if (_fired || !_active) return;
    _fired = true;
    onAnomaly(anomaly);
  }

  void stop() {
    _active = false;
    _sub?.cancel();
    _timer?.cancel();
    _fired = true;
  }

  void acknowledge() {
    _fired = false;
    _lastMoved = DateTime.now();
  }

  double _remainingDistanceM(LatLng point) {
    if (route.length < 2) return 0;
    var nearestIdx = 0;
    var best = double.infinity;
    for (var i = 0; i < route.length; i++) {
      final d = Geolocator.distanceBetween(
        point.latitude,
        point.longitude,
        route[i].latitude,
        route[i].longitude,
      );
      if (d < best) {
        best = d;
        nearestIdx = i;
      }
    }
    var remaining = 0.0;
    for (var i = nearestIdx; i < route.length - 1; i++) {
      remaining += Geolocator.distanceBetween(
        route[i].latitude,
        route[i].longitude,
        route[i + 1].latitude,
        route[i + 1].longitude,
      );
    }
    return remaining;
  }

  double _distanceToRoute(LatLng point) {
    var best = double.infinity;
    for (var i = 0; i < route.length - 1; i++) {
      best = math.min(best, _pointToSegmentM(point, route[i], route[i + 1]));
    }
    return best;
  }

  double _pointToSegmentM(LatLng point, LatLng a, LatLng b) {
    const metersPerDegreeLat = 111320.0;
    final metersPerDegreeLng = 111320.0 * math.cos(point.latitude * math.pi / 180);
    final ax = (a.longitude - point.longitude) * metersPerDegreeLng;
    final ay = (a.latitude - point.latitude) * metersPerDegreeLat;
    final bx = (b.longitude - point.longitude) * metersPerDegreeLng;
    final by = (b.latitude - point.latitude) * metersPerDegreeLat;
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + t * dx;
    final cy = ay + t * dy;
    return math.sqrt(cx * cx + cy * cy);
  }
}
