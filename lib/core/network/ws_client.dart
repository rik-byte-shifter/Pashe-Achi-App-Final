import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/token_storage.dart';
import 'api_config.dart';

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

class WebSocketChannelClient implements WsClient {
  WebSocketChannelClient({
    required TokenStorage tokenStorage,
    String wsUrl = ApiConfig.wsBaseUrl,
  })  : _tokenStorage = tokenStorage,
        _wsUrl = wsUrl;

  final TokenStorage _tokenStorage;
  final String _wsUrl;
  final _controller = StreamController<WsEvent>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  bool _connected = false;

  @override
  Stream<WsEvent> get events => _controller.stream;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect() async {
    if (_connected) return;
    final tokens = await _tokenStorage.read();
    if (tokens == null) return;
    final uri = Uri.parse(_wsUrl).replace(
      queryParameters: {'token': tokens.accessToken},
    );
    _channel = WebSocketChannel.connect(uri);
    _connected = true;
    _sub = _channel!.stream.listen(
      (raw) {
        try {
          final decoded = jsonDecode(raw.toString());
          if (decoded is Map<String, dynamic>) {
            _controller.add(WsEvent.fromJson(decoded));
          }
        } catch (_) {}
      },
      onDone: () => _connected = false,
      onError: (_) => _connected = false,
    );
  }

  @override
  void subscribe(String channel) {
    _channel?.sink.add(jsonEncode({'action': 'subscribe', 'channel': channel}));
  }

  @override
  void unsubscribe(String channel) {
    _channel?.sink.add(jsonEncode({'action': 'unsubscribe', 'channel': channel}));
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
  }
}
