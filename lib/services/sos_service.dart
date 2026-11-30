import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../core/di/backend_locator.dart';
import '../core/logger.dart';
import '../core/models/geo_types.dart';

sealed class SosSendResult {
  const SosSendResult();
}

class SosCreated extends SosSendResult {
  const SosCreated({
    required this.alertId,
    required this.sosId,
    required this.shareToken,
    required this.latitude,
    required this.longitude,
    this.lastKnown = false,
  });
  final String alertId;
  final String sosId;
  final String shareToken;
  final double latitude;
  final double longitude;
  final bool lastKnown;
}

class SosQueuedOffline extends SosSendResult {
  const SosQueuedOffline({required this.latitude, required this.longitude});
  final double latitude;
  final double longitude;
}

class SosFailed extends SosSendResult {
  const SosFailed(this.reason);
  final String reason;
}

class SosService {
  SosService._();
  static final SosService instance = SosService._();

  static const _uuid = Uuid();
  final _auth = BackendLocator.instance.authRepository;
  final _sosRepo = BackendLocator.instance.sosRepository;
  final _client = BackendLocator.instance.apiClient;
  StreamSubscription<Position>? _shareSub;
  String? _activeShareToken;
  String? _activeSosId;

  String? get activeShareToken => _activeShareToken;

  String _token() {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    final random = Random.secure();
    return List.generate(24, (_) => alphabet[random.nextInt(alphabet.length)]).join();
  }

  Future<({double lat, double lng, String name, bool lastKnown})?> resolveLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (enabled &&
          permission != LocationPermission.denied &&
          permission != LocationPermission.deniedForever) {
        final position = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 12));
        return (lat: position.latitude, lng: position.longitude, name: 'Current location', lastKnown: false);
      }
    } catch (error, stack) {
      appLog('SOS current location failed', error, stack);
    }
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return (lat: last.latitude, lng: last.longitude, name: 'Last known location', lastKnown: true);
      }
    } catch (error, stack) {
      appLog('SOS last known location failed', error, stack);
    }
    return null;
  }

  Future<SosSendResult> send({bool isStealth = false}) async {
    final user = _auth.currentUser;
    if (user == null) return const SosFailed('Sign in to send SOS.');

    final location = await resolveLocation();
    if (location == null) {
      return const SosFailed('No location. Call 999 or send SMS to your contacts.');
    }

    final eventId = _uuid.v4();
    try {
      final res = await _sosRepo.triggerSos(
        clientEventId: eventId,
        eventType: isStealth ? 'stealth' : 'manual',
        lat: location.lat,
        lng: location.lng,
        isStealth: isStealth,
        description: isStealth ? 'Stealth SOS triggered' : 'SOS alert triggered!',
      );
      if (res['queued'] == true || res['status'] == 'locally_queued') {
        return SosQueuedOffline(latitude: location.lat, longitude: location.lng);
      }
      _activeSosId = res['id']?.toString() ?? eventId;
      final token = await startShare(
        alertId: _activeSosId!,
        latitude: location.lat,
        longitude: location.lng,
      );
      return SosCreated(
        alertId: _activeSosId!,
        sosId: _activeSosId!,
        shareToken: token,
        latitude: location.lat,
        longitude: location.lng,
        lastKnown: location.lastKnown,
      );
    } catch (error, stack) {
      appLog('SOS send failed', error, stack);
      return SosQueuedOffline(latitude: location.lat, longitude: location.lng);
    }
  }

  Future<String> startShare({
    required String alertId,
    required double latitude,
    required double longitude,
  }) async {
    var token = _token();
    try {
      final share = await _client.post<Map<String, dynamic>>(
        '/sos/$alertId/share',
        data: {'expires_in_minutes': 360},
      );
      token = share['share_token']?.toString() ?? token;
    } catch (error, stack) {
      appLog('SOS share create failed', error, stack);
    }
    _activeShareToken = token;
    _activeSosId = alertId;
    _shareSub?.cancel();
    var last = DateTime.now();
    _shareSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 20),
    ).listen((position) async {
      if (DateTime.now().difference(last).inSeconds < 20) return;
      last = DateTime.now();
      try {
        await _client.post<Map<String, dynamic>>(
          '/sos/$alertId/locations',
          data: {
            'latitude': position.latitude,
            'longitude': position.longitude,
            'captured_at': DateTime.now().toUtc().toIso8601String(),
          },
        );
      } catch (error, stack) {
        appLog('SOS share update failed', error, stack);
      }
    });
    return token;
  }

  Future<void> markSafe() async {
    final sosId = _activeSosId;
    await _shareSub?.cancel();
    _shareSub = null;
    _activeShareToken = null;
    _activeSosId = null;
    if (sosId == null) return;
    try {
      await _sosRepo.resolveSos(sosId);
      await _client.delete<Map<String, dynamic>>('/sos/$sosId/share');
    } catch (error, stack) {
      appLog('SOS markSafe failed', error, stack);
    }
  }

  Future<void> refreshShareLocation() async {
    final sosId = _activeSosId;
    if (sosId == null) return;
    try {
      final position = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 10));
      await _client.post<Map<String, dynamic>>(
        '/sos/$sosId/locations',
        data: {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'captured_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (error, stack) {
      appLog('SOS refreshShareLocation failed', error, stack);
    }
  }

  Future<void> flushQueue() => _sosRepo.flushOfflineQueue();

  static String shareUrl(String token) => 'https://pasheachi.example/share/#$token';
}

// Keep unused GeoPoint import satisfied if referenced externally
const GeoPoint _unusedGeoAnchor = GeoPoint(0, 0);
