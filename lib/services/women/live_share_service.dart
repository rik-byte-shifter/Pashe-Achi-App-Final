import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../core/di/backend_locator.dart';

class LiveShareService {
  final _client = BackendLocator.instance.apiClient;
  StreamSubscription<Position>? _sub;
  String? _rideId;

  String? get id => _rideId;

  Future<String> start(
    List<String> memberUids, {
    Duration duration = const Duration(hours: 2),
    Map<String, dynamic>? vehicle,
  }) async {
    final position = await Geolocator.getCurrentPosition();
    final ride = await _client.post<Map<String, dynamic>>(
      '/rides',
      data: {
        'vehicle_type': vehicle?['type'] ?? 'cng',
        if (vehicle?['plate'] != null) 'vehicle_info': vehicle!['plate'],
        'latitude': position.latitude,
        'longitude': position.longitude,
      },
    );
    _rideId = ride['id'].toString();
    var last = DateTime.now();
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15),
    ).listen((pos) {
      if (DateTime.now().difference(last).inSeconds < 15 || _rideId == null) return;
      last = DateTime.now();
      _client.post<Map<String, dynamic>>(
        '/rides/$_rideId/locations',
        data: {'latitude': pos.latitude, 'longitude': pos.longitude},
      );
    });
    return _rideId!;
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    if (_rideId != null) {
      await _client.post<Map<String, dynamic>>('/rides/$_rideId/complete');
      _rideId = null;
    }
  }
}
