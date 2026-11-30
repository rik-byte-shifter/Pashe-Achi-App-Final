import 'package:geolocator/geolocator.dart';

import '../core/di/backend_locator.dart';
import '../core/geo/geohash.dart';
import '../core/logger.dart';

class TopicService {
  TopicService._();
  static final TopicService instance = TopicService._();

  Future<void> refresh() async {
    if (BackendLocator.instance.authRepository.currentUser == null) return;
    try {
      final position = await Geolocator.getCurrentPosition();
      final hash5 = GeoHash.encode(position.latitude, position.longitude, precision: 5);
      await BackendLocator.instance.pushDeliveryProvider.startForegroundListener('alerts:global');
      appLog('Subscribed foreground listener for region gh5_$hash5');
    } catch (error, stack) {
      appLog('Topic refresh failed', error, stack);
    }
  }
}
