import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final String sessionId;
  final DateTime expiresAt;

  bool get isAccessExpired =>
      DateTime.now().toUtc().isAfter(expiresAt.subtract(const Duration(seconds: 30)));
}

abstract class TokenStorage {
  Future<AuthTokens?> read();
  Future<void> write(AuthTokens tokens);
  Future<void> clear();
}

/// Android Keystore / iOS Keychain-backed token storage.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _kAccess = 'pashe_access_token_v2';
  static const _kRefresh = 'pashe_refresh_token_v2';
  static const _kSession = 'pashe_session_id_v2';
  static const _kExpiresAt = 'pashe_access_expires_at_v2';

  final FlutterSecureStorage _storage;

  @override
  Future<AuthTokens?> read() async {
    final access = await _storage.read(key: _kAccess);
    final refresh = await _storage.read(key: _kRefresh);
    final session = await _storage.read(key: _kSession);
    final expRaw = await _storage.read(key: _kExpiresAt);
    if (access == null || refresh == null || session == null || expRaw == null) {
      return null;
    }
    final exp = DateTime.tryParse(expRaw);
    if (exp == null) return null;
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh,
      sessionId: session,
      expiresAt: exp.toUtc(),
    );
  }

  @override
  Future<void> write(AuthTokens tokens) async {
    await Future.wait([
      _storage.write(key: _kAccess, value: tokens.accessToken),
      _storage.write(key: _kRefresh, value: tokens.refreshToken),
      _storage.write(key: _kSession, value: tokens.sessionId),
      _storage.write(key: _kExpiresAt, value: tokens.expiresAt.toUtc().toIso8601String()),
    ]);
  }

  @override
  Future<void> clear() async {
    await Future.wait([
      _storage.delete(key: _kAccess),
      _storage.delete(key: _kRefresh),
      _storage.delete(key: _kSession),
      _storage.delete(key: _kExpiresAt),
    ]);
  }
}

class InMemoryTokenStorage implements TokenStorage {
  AuthTokens? _tokens;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> write(AuthTokens tokens) async => _tokens = tokens;

  @override
  Future<void> clear() async => _tokens = null;
}
