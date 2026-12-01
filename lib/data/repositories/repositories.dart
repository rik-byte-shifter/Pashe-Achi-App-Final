import '../models/auth_user.dart';

abstract class AuthRepository {
  AuthUser? get currentUser;
  Stream<AuthUser?> get authStateChanges;

  Future<AuthUser?> restoreSession();

  Future<AuthUser> register({
    required String email,
    required String password,
    required String displayName,
    String preferredLanguage = 'en',
  });

  Future<AuthUser> login({
    required String email,
    required String password,
  });

  Future<AuthUser> loginWithGoogleIdToken(String idToken, {String? accessToken});

  Future<void> logout();
  Future<void> logoutAll();
  Future<void> requestPasswordReset(String email);
  Future<void> resetPassword({required String token, required String newPassword});
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<void> verifyEmail(String token);
}

abstract class UserRepository {
  Future<Map<String, dynamic>> getMyProfile();
  Future<Map<String, dynamic>> updateMyProfile(Map<String, dynamic> fields);
  Future<void> updatePresence({required double lat, required double lng, required bool isOnline});
}

abstract class SosRepository {
  Future<Map<String, dynamic>> triggerSos({
    required String clientEventId,
    required String eventType,
    double? lat,
    double? lng,
    double? accuracyM,
    bool isStealth = false,
    bool isAutomatic = false,
    String? description,
  });
  Future<void> flushOfflineQueue();
  Future<void> resolveSos(String sosId);
}

abstract class AlertRepository {
  Future<List<Map<String, dynamic>>> fetchNearbyAlerts({
    required double lat,
    required double lng,
    double radiusKm = 5.0,
  });
  Future<Map<String, dynamic>> createAlert(Map<String, dynamic> payload);
  Future<void> voteAlert({required String alertId, required String choice});
}

abstract class ChatRepository {
  Future<List<Map<String, dynamic>>> listConversations();
  Future<List<Map<String, dynamic>>> fetchMessages(String conversationId, {int limit = 50});
  Future<Map<String, dynamic>> sendMessage(String conversationId, {required String text});
  Future<void> blockUser(String userId);
}

abstract class ContactRepository {
  Future<List<Map<String, dynamic>>> listContacts();
  Future<Map<String, dynamic>> addContact(Map<String, dynamic> payload);
  Future<void> deleteContact(String contactId);
}

abstract class HazardRepository {
  Future<Map<String, dynamic>> fetchCurrentHazards({required double lat, required double lng});
  Future<List<Map<String, dynamic>>> fetchDivisionResilience();
  Future<Map<String, dynamic>> planSaferRoute({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
  });
}

abstract class NotificationRepository {
  Future<void> registerDeviceSubscription({
    required String provider,
    String? endpoint,
    String? publicKey,
  });
  Future<List<Map<String, dynamic>>> listNotifications();
  Future<void> markRead(String notificationId);
}

abstract class SafetyRepository {
  Future<Map<String, dynamic>> startCheckin({required DateTime dueAt, String? note});
  Future<void> completeCheckin(String checkinId);
  Future<Map<String, dynamic>> startRide({String vehicleType = 'cng', String? destination});
  Future<void> completeRide(String rideId);
}
