import '../../core/network/api_client.dart';
import 'repositories.dart';

class FastApiAlertRepository implements AlertRepository {
  FastApiAlertRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Map<String, dynamic>>> fetchNearbyAlerts({
    required double lat,
    required double lng,
    double radiusKm = 5.0,
  }) async {
    final data = await _client.get<List<dynamic>>(
      '/alerts/nearby',
      queryParameters: {'lat': lat, 'lng': lng, 'radius_km': radiusKm},
    );
    return data.cast<Map<String, dynamic>>();
  }

  @override
  Future<Map<String, dynamic>> createAlert(Map<String, dynamic> payload) {
    return _client.post<Map<String, dynamic>>('/alerts', data: payload);
  }

  @override
  Future<void> voteAlert({required String alertId, required String choice}) async {
    await _client.post<Map<String, dynamic>>(
      '/alerts/$alertId/vote',
      data: {'choice': choice},
    );
  }
}

class FastApiChatRepository implements ChatRepository {
  FastApiChatRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Map<String, dynamic>>> listConversations() async {
    final data = await _client.get<List<dynamic>>('/chats');
    return data.cast<Map<String, dynamic>>();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMessages(String conversationId, {int limit = 50}) async {
    final data = await _client.get<List<dynamic>>(
      '/chats/$conversationId/messages',
      queryParameters: {'limit': limit},
    );
    return data.cast<Map<String, dynamic>>();
  }

  @override
  Future<Map<String, dynamic>> sendMessage(String conversationId, {required String text}) {
    return _client.post<Map<String, dynamic>>(
      '/chats/$conversationId/messages',
      data: {'message_type': 'text', 'ciphertext': text},
    );
  }

  @override
  Future<void> blockUser(String userId) async {
    await _client.post<Map<String, dynamic>>('/users/$userId/block');
  }
}

class FastApiContactRepository implements ContactRepository {
  FastApiContactRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Map<String, dynamic>>> listContacts() async {
    final data = await _client.get<List<dynamic>>('/contacts');
    return data.cast<Map<String, dynamic>>();
  }

  @override
  Future<Map<String, dynamic>> addContact(Map<String, dynamic> payload) {
    return _client.post<Map<String, dynamic>>('/contacts', data: payload);
  }

  @override
  Future<void> deleteContact(String contactId) async {
    await _client.delete<Map<String, dynamic>>('/contacts/$contactId');
  }
}

class FastApiSafetyRepository implements SafetyRepository {
  FastApiSafetyRepository(this._client);

  final ApiClient _client;

  @override
  Future<Map<String, dynamic>> startCheckin({required DateTime dueAt, String? note}) {
    return _client.post<Map<String, dynamic>>(
      '/checkins',
      data: {
        'due_at': dueAt.toUtc().toIso8601String(),
        if (note != null) 'note': note,
      },
    );
  }

  @override
  Future<void> completeCheckin(String checkinId) async {
    await _client.post<Map<String, dynamic>>('/checkins/$checkinId/complete');
  }

  @override
  Future<Map<String, dynamic>> startRide({String vehicleType = 'cng', String? destination}) {
    return _client.post<Map<String, dynamic>>(
      '/rides',
      data: {
        'vehicle_type': vehicleType,
        if (destination != null) 'destination': destination,
      },
    );
  }

  @override
  Future<void> completeRide(String rideId) async {
    await _client.post<Map<String, dynamic>>('/rides/$rideId/complete');
  }
}

class FastApiUserRepository implements UserRepository {
  FastApiUserRepository(this._client);

  final ApiClient _client;

  @override
  Future<Map<String, dynamic>> getMyProfile() {
    return _client.get<Map<String, dynamic>>('/users/me');
  }

  @override
  Future<Map<String, dynamic>> updateMyProfile(Map<String, dynamic> fields) {
    return _client.patch<Map<String, dynamic>>('/users/me', data: fields);
  }

  @override
  Future<void> updatePresence({
    required double lat,
    required double lng,
    required bool isOnline,
  }) async {
    await _client.post<Map<String, dynamic>>(
      '/users/me/presence',
      data: {'latitude': lat, 'longitude': lng, 'is_online': isOnline},
    );
  }
}

class FastApiNotificationRepository implements NotificationRepository {
  FastApiNotificationRepository(this._client);

  final ApiClient _client;

  @override
  Future<void> registerDeviceSubscription({
    required String provider,
    String? endpoint,
    String? publicKey,
  }) async {
    await _client.post<Map<String, dynamic>>(
      '/notifications/subscriptions',
      data: {
        'provider': provider,
        if (endpoint != null) 'endpoint': endpoint,
        if (publicKey != null) 'public_key': publicKey,
      },
    );
  }

  @override
  Future<List<Map<String, dynamic>>> listNotifications() async {
    final data = await _client.get<List<dynamic>>('/notifications');
    return data.cast<Map<String, dynamic>>();
  }

  @override
  Future<void> markRead(String notificationId) async {
    await _client.post<Map<String, dynamic>>('/notifications/$notificationId/read');
  }
}
