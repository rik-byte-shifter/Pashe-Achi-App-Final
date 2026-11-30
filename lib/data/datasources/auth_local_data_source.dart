import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/auth/token_storage.dart';
import '../../core/storage/app_database.dart';
import '../models/auth_user.dart';

class AuthLocalDataSource {
  AuthLocalDataSource({
    required TokenStorage tokenStorage,
    required AppDatabase database,
  })  : _tokenStorage = tokenStorage,
        _database = database;

  final TokenStorage _tokenStorage;
  final AppDatabase _database;

  Future<AuthTokens?> readTokens() => _tokenStorage.read();

  Future<void> saveSession(AuthSessionResult session) async {
    await _tokenStorage.write(
      AuthTokens(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        sessionId: session.sessionId,
        expiresAt: DateTime.now().toUtc().add(Duration(seconds: session.expiresIn)),
      ),
    );
    await cacheUser(session.user);
  }

  Future<void> cacheUser(AuthUser user) async {
    await _database.upsertUser(
      CachedUsersCompanion.insert(
        id: user.id,
        email: Value(user.email),
        displayName: user.displayName,
        preferredLanguage: Value(user.preferredLanguage),
        emailVerified: Value(user.emailVerified),
        rolesJson: Value(jsonEncode(user.roles)),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<AuthUser?> readCachedUser(String userId) async {
    final row = await _database.getCurrentUser(userId);
    if (row == null) return null;
    return _toAuthUser(row);
  }

  Future<AuthUser?> readAnyCachedUser() async {
    final row = await _database.getLatestUser();
    if (row == null) return null;
    return _toAuthUser(row);
  }

  AuthUser _toAuthUser(CachedUser row) {
    final roles = List<String>.from(jsonDecode(row.rolesJson) as List);
    return AuthUser(
      id: row.id,
      email: row.email,
      displayName: row.displayName,
      preferredLanguage: row.preferredLanguage,
      emailVerified: row.emailVerified,
      roles: roles,
    );
  }

  Future<void> clearSession() async {
    await _tokenStorage.clear();
    await _database.clearUsers();
  }
}
