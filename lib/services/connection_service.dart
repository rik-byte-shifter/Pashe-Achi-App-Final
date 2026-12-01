import '../core/di/backend_locator.dart';

class SearchUserResult {
  const SearchUserResult({
    required this.id,
    required this.displayName,
    this.email,
    this.photoUrl,
    this.isOnline = false,
    this.connectionStatus = 'none',
    this.connectionDirection = 'none',
    this.inCloseCircle = false,
  });

  final String id;
  final String displayName;
  final String? email;
  final String? photoUrl;
  final bool isOnline;
  final String connectionStatus;
  final String connectionDirection;
  final bool inCloseCircle;

  factory SearchUserResult.fromJson(Map<String, dynamic> json) {
    return SearchUserResult(
      id: json['id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'User',
      email: json['email']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      isOnline: json['is_online'] == true,
      connectionStatus: json['connection_status']?.toString() ?? 'none',
      connectionDirection: json['connection_direction']?.toString() ?? 'none',
      inCloseCircle: json['in_close_circle'] == true,
    );
  }
}

class ConnectedUser {
  const ConnectedUser({
    required this.connectionId,
    required this.userId,
    required this.displayName,
    this.email,
    this.phoneNumber,
    this.photoUrl,
    this.isOnline = false,
    this.lastSeenAt,
    this.inMyCloseCircle = false,
    this.iAmInTheirCloseCircle = false,
  });

  final String connectionId;
  final String userId;
  final String displayName;
  final String? email;
  final String? phoneNumber;
  final String? photoUrl;
  final bool isOnline;
  final String? lastSeenAt;
  final bool inMyCloseCircle;
  final bool iAmInTheirCloseCircle;

  factory ConnectedUser.fromJson(Map<String, dynamic> json) {
    return ConnectedUser(
      connectionId: json['connection_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'User',
      email: json['email']?.toString(),
      phoneNumber: json['phone_number']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      isOnline: json['is_online'] == true,
      lastSeenAt: json['last_seen_at']?.toString(),
      inMyCloseCircle: json['in_my_close_circle'] == true,
      iAmInTheirCloseCircle: json['i_am_in_their_close_circle'] == true,
    );
  }
}

class ConnectionRequestItem {
  const ConnectionRequestItem({
    required this.connectionId,
    required this.userId,
    required this.displayName,
    this.email,
    this.photoUrl,
    this.createdAt,
  });

  final String connectionId;
  final String userId;
  final String displayName;
  final String? email;
  final String? photoUrl;
  final DateTime? createdAt;

  factory ConnectionRequestItem.fromJson(Map<String, dynamic> json) {
    return ConnectionRequestItem(
      connectionId: json['connection_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'User',
      email: json['email']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

class ConnectionsSnapshot {
  const ConnectionsSnapshot({
    required this.connections,
    required this.incoming,
    required this.outgoing,
  });

  final List<ConnectedUser> connections;
  final List<ConnectionRequestItem> incoming;
  final List<ConnectionRequestItem> outgoing;
}

class ConnectionService {
  ConnectionService._();
  static final ConnectionService instance = ConnectionService._();

  final _client = BackendLocator.instance.apiClient;

  Future<List<SearchUserResult>> searchUsers(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final res = await _client.get<List<dynamic>>(
      '/users/search',
      queryParameters: {'q': q},
    );
    return res
        .whereType<Map>()
        .map((e) => SearchUserResult.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ConnectionsSnapshot> getConnections() async {
    final res = await _client.get<Map<String, dynamic>>('/connections');
    final conns = (res['connections'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ConnectedUser.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final incoming = (res['incoming_requests'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ConnectionRequestItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final outgoing = (res['outgoing_requests'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ConnectionRequestItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return ConnectionsSnapshot(
      connections: conns,
      incoming: incoming,
      outgoing: outgoing,
    );
  }

  Future<String> sendRequest({String? targetUserId, String? identifier}) async {
    final data = <String, dynamic>{};
    if (targetUserId != null) data['target_user_id'] = targetUserId;
    if (identifier != null) data['identifier'] = identifier;
    final res = await _client.post<Map<String, dynamic>>(
      '/connections/request',
      data: data,
    );
    return res['status']?.toString() ?? 'pending';
  }

  Future<void> acceptRequest(String connectionId) async {
    await _client.post<Map<String, dynamic>>('/connections/$connectionId/accept');
  }

  Future<void> declineRequest(String connectionId) async {
    await _client.post<Map<String, dynamic>>('/connections/$connectionId/decline');
  }

  Future<void> removeConnection(String peerUserId) async {
    await _client.delete<Map<String, dynamic>>('/connections/$peerUserId');
  }
}
