import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../core/di/backend_locator.dart';
import '../core/logger.dart';
import '../core/models/geo_types.dart';
import '../data/models/auth_user.dart';
import '../models/user_model.dart';

class UserService {
  UserModel _fromBackendJson(Map<String, dynamic> data, {String? fallbackId}) {
    final now = Timestamp.now();
    final id = (data['id'] ?? data['uid'] ?? fallbackId ?? '').toString();
    final lat = (data['latitude'] as num?)?.toDouble();
    final lng = (data['longitude'] as num?)?.toDouble();
    return UserModel(
      uid: id,
      email: (data['email'] as String?) ?? '',
      name: (data['display_name'] as String?) ?? (data['name'] as String?) ?? '',
      phoneNumber: (data['phone_number'] as String?) ?? (data['phoneNumber'] as String?),
      photoUrl: (data['photo_url'] as String?) ?? (data['photoUrl'] as String?),
      ageRange: (data['age_range'] as String?) ?? (data['ageRange'] as String?),
      gender: data['gender'] as String?,
      bloodGroup: (data['blood_group'] as String?) ?? (data['bloodGroup'] as String?),
      cityArea: (data['city_area'] as String?) ?? (data['cityArea'] as String?),
      occupationType: (data['occupation_type'] as String?) ?? (data['occupationType'] as String?),
      workplaceInstitutionName:
          (data['workplace_institution_name'] as String?) ?? (data['workplaceInstitutionName'] as String?),
      emergencyNote: (data['emergency_note'] as String?) ?? (data['emergencyNote'] as String?),
      alternativePhoneNumber:
          (data['alternative_phone_number'] as String?) ?? (data['alternativePhoneNumber'] as String?),
      emergencyContacts: (data['emergency_contacts'] as List?)?.map((e) => e.toString()).toList() ??
          (data['emergencyContacts'] as List?)?.map((e) => e.toString()).toList() ??
          const <String>[],
      isOnline: (data['is_online'] as bool?) ?? (data['isOnline'] as bool?) ?? true,
      createdAt: now,
      lastSeen: now,
      lastKnownLocation: (lat != null && lng != null) ? GeoPoint(lat, lng) : null,
      preferences: (data['preferences'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
    );
  }

  Stream<UserModel?> get currentUserStream async* {
    final authRepo = BackendLocator.instance.authRepository;
    await for (final user in authRepo.authStateChanges) {
      if (user == null) {
        yield null;
      } else {
        yield await getUserById(user.id) ??
            UserModel(
              uid: user.id,
              email: user.email ?? '',
              name: user.displayName,
              createdAt: Timestamp.now(),
              lastSeen: Timestamp.now(),
            );
      }
    }
  }

  Future<void> createOrUpdateUser(AuthUser user) async {
    try {
      await BackendLocator.instance.apiClient.patch<Map<String, dynamic>>(
        '/users/me',
        data: {
          'display_name': user.displayName,
          'preferred_language': user.preferredLanguage,
        },
      );
    } catch (e) {
      appLog('Error updating user record: $e');
    }
  }

  Future<void> updateUserLocation(Position position) async {
    try {
      final user = BackendLocator.instance.authRepository.currentUser;
      if (user == null) return;
      await BackendLocator.instance.apiClient.post<Map<String, dynamic>>(
        '/users/me/presence',
        data: {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'is_online': true,
        },
      );
    } catch (e) {
      appLog('Error updating user location: $e');
    }
  }

  Future<void> updateOnlineStatus(bool isOnline) async {
    try {
      final user = BackendLocator.instance.authRepository.currentUser;
      if (user == null) return;
      await BackendLocator.instance.apiClient.post<Map<String, dynamic>>(
        '/users/me/presence',
        data: {'is_online': isOnline},
      );
    } catch (e) {
      appLog('Error updating online status: $e');
    }
  }

  Future<void> updateUserProfile({
    String? name,
    String? phoneNumber,
    String? photoUrl,
    String? ageRange,
    String? gender,
    String? bloodGroup,
    String? cityArea,
    String? occupationType,
    String? workplaceInstitutionName,
    String? emergencyNote,
    String? alternativePhoneNumber,
    List<String>? emergencyContacts,
    Map<String, dynamic>? preferences,
  }) async {
    try {
      final user = BackendLocator.instance.authRepository.currentUser;
      if (user == null) throw Exception('User not authenticated');

      final payload = <String, dynamic>{};
      if (name != null) payload['display_name'] = name;
      if (phoneNumber != null && phoneNumber.trim().isNotEmpty) {
        payload['phone_number'] = phoneNumber.trim();
      }
      if (photoUrl != null && photoUrl.trim().isNotEmpty) {
        payload['photo_url'] = photoUrl.trim();
      }
      if (ageRange != null) payload['age_range'] = ageRange.trim();
      if (gender != null) payload['gender'] = gender.trim();
      if (bloodGroup != null) payload['blood_group'] = bloodGroup.trim();
      if (cityArea != null) payload['city_area'] = cityArea.trim();
      if (occupationType != null) payload['occupation_type'] = occupationType.trim();
      if (workplaceInstitutionName != null) {
        payload['workplace_institution_name'] = workplaceInstitutionName.trim();
      }
      if (emergencyNote != null) payload['emergency_note'] = emergencyNote.trim();
      if (alternativePhoneNumber != null) {
        payload['alternative_phone_number'] = alternativePhoneNumber.trim();
      }
      if (emergencyContacts != null) payload['emergency_contacts'] = emergencyContacts;
      if (preferences != null) payload['preferences'] = preferences;

      await BackendLocator.instance.apiClient.patch<Map<String, dynamic>>(
        '/users/me',
        data: payload,
      );
    } catch (e) {
      appLog('Error updating user profile: $e');
      rethrow;
    }
  }

  Stream<List<UserModel>> getNearbyUsers(GeoPoint center, {double radiusKm = 5.0}) async* {
    try {
      final res = await BackendLocator.instance.apiClient.get<dynamic>(
        '/users/nearby',
        queryParameters: {
          'lat': center.latitude,
          'lng': center.longitude,
          'radius_km': radiusKm,
        },
      );
      if (res is List) {
        yield res
            .whereType<Map>()
            .map((e) => _fromBackendJson(Map<String, dynamic>.from(e)))
            .toList();
      } else {
        yield const <UserModel>[];
      }
    } catch (_) {
      yield const <UserModel>[];
    }
  }

  Future<UserModel?> getUserById(String uid) async {
    try {
      final path = uid == BackendLocator.instance.authRepository.currentUser?.id
          ? '/users/me'
          : '/users/$uid';
      final data = await BackendLocator.instance.apiClient.get<Map<String, dynamic>>(path);
      return _fromBackendJson(data, fallbackId: uid);
    } catch (e) {
      appLog('Error getting user by ID: $e');
      return null;
    }
  }

  Future<void> updateFCMToken() async {
    // Push delivery now uses FastAPI WebSockets + local notifications; no FCM token required.
  }

  Future<void> deleteUserAccount() async {
    try {
      final user = BackendLocator.instance.authRepository.currentUser;
      if (user == null) throw Exception('User not authenticated');
      await BackendLocator.instance.apiClient.delete<void>('/users/me');
      await BackendLocator.instance.authRepository.logout();
    } catch (e) {
      appLog('Error deleting user account: $e');
      rethrow;
    }
  }
}
