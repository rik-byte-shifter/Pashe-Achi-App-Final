import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/token_storage.dart';
import 'server_config.dart';

class WsEvent {
  const WsEvent({
    required this.eventId,
    required this.eventType,
    required this.resourceId,
    required this.occurredAt,
    required this.data,
  });

  final String eventId;
  final String eventType;
  final String resourceId;
  final DateTime occurredAt;
  final Map<String, dynamic> data;

  factory WsEvent.fromJson(Map<String, dynamic> json) {
    return WsEvent(
      eventId: json['event_id']?.toString() ?? '',
      eventType: json['event_type']?.toString() ?? '',
      resourceId: json['resource_id']?.toString() ?? '',
      occurredAt: DateTime.tryParse(json['occurred_at']?.toString() ?? '') ?? DateTime.now().toUtc(),
      data: Map<String, dynamic>.from(json['data'] as Map? ?? const {}),
    );
  }
}

abstract class WsClient {
  Stream<WsEvent> get events;
  bool get isConnected;
  Future<void> connect();
  void subscribe(String channel);
  void unsubscribe(String channel);
  Future<void> disconnect();
}

typedef TokenRefresher = Future<void> Function();

/// WebSocket client that survives tunnel/server restarts: reconnects with
/// backoff, refreshes the access token first, re-subscribes channels, and
/// pings so proxies do not drop an idle socket.
class WebSocketChannelClient implements WsClient {
  WebSocketChannelClient({
    required TokenStorage tokenStorage,
    String? wsUrl,
    this.refreshToken,
  })  : _tokenStorage = tokenStorage,
        _fixedWsUrl = wsUrl;

  final TokenStorage _tokenStorage;
  final String? _fixedWsUrl;
  final TokenRefresher? refreshToken;
  String get _wsUrl => _fixedWsUrl ?? ServerConfig.wsBase;

  final _controller = StreamController<WsEvent>.broadcast();
  final Set<String> _channels = {};
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  bool _connected = false;
  bool _connecting = false;
  bool _wanted = false;
  int _attempt = 0;

  @override
  Stream<WsEvent> get events => _controller.stream;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect() async {
    _wanted = true;
    if (_connected || _connecting) return;
    _connecting = true;
    try {
      if (_attempt > 0 && refreshToken != null) {
        try {
          await refreshToken!();
        } catch (_) {}
      }
      final tokens = await _tokenStorage.read();
      if (tokens == null) {
        _wanted = false;
        return;
      }
      final uri = Uri.parse(_wsUrl).replace(queryParameters: {'token': tokens.accessToken});
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 10));
      _channel = channel;
      _connected = true;
      _attempt = 0;
      _sub = channel.stream.listen(
        _onMessage,
        onDone: _onClosed,
        onError: (_) => _onClosed(),
        cancelOnError: true,
      );
      for (final c in _channels) {
        _send({'action': 'subscribe', 'channel': c});
      }
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) => _send({'action': 'ping'}));
    } catch (_) {
      _connected = false;
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is Map<String, dynamic> && decoded['event_type'] != null) {
        _controller.add(WsEvent.fromJson(decoded));
      }
    } catch (_) {}
  }

  void _onClosed() {
    _connected = false;
    _pingTimer?.cancel();
    _sub = null;
    _channel = null;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_wanted) return;
    _reconnectTimer?.cancel();
    _attempt = (_attempt + 1).clamp(1, 6);
    final delay = Duration(seconds: [2, 3, 5, 8, 15, 30][_attempt - 1]);
    _reconnectTimer = Timer(delay, () {
      // ignore: discarded_futures
      connect();
    });
  }

  void _send(Map<String, dynamic> message) {
    if (!_connected) return;
    try {
      _channel?.sink.add(jsonEncode(message));
    } catch (_) {}
  }

  @override
  void subscribe(String channel) {
    _channels.add(channel);
    _send({'action': 'subscribe', 'channel': channel});
  }

  @override
  void unsubscribe(String channel) {
    _channels.remove(channel);
    _send({'action': 'unsubscribe', 'channel': channel});
  }

  @override
  Future<void> disconnect() async {
    _wanted = false;
    _connected = false;
    _channels.clear();
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
  }
}

