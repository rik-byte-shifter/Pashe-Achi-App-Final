import 'dart:async';

import '../../core/network/ws_client.dart';

/// Zero-Firebase push delivery abstraction.
///
/// Combines:
/// 1. Foreground WebSocket channel updates while app is active.
/// 2. Optional UnifiedPush distributor registration when a compatible distributor is installed.
/// 3. Periodic WorkManager sync fallback (delayed, never claimed as instant background push).
abstract class PushDeliveryProvider {
  Future<bool> isUnifiedPushDistributorAvailable();
  Future<void> startForegroundListener(String channel);
  Stream<WsEvent> get foregroundEvents;
  Future<void> stop();
}

class PashePushDeliveryProvider implements PushDeliveryProvider {
  PashePushDeliveryProvider({required WsClient wsClient}) : _wsClient = wsClient;

  final WsClient _wsClient;

  @override
  Future<bool> isUnifiedPushDistributorAvailable() async {
    // UnifiedPush requires a user-installed Android distributor (e.g., ntfy / Sunup).
    // Returns false until a native distributor check is explicitly verified.
    return false;
  }

  @override
  Future<void> startForegroundListener(String channel) async {
    await _wsClient.connect();
    _wsClient.subscribe(channel);
  }

  @override
  Stream<WsEvent> get foregroundEvents => _wsClient.events;

  @override
  Future<void> stop() => _wsClient.disconnect();
}
