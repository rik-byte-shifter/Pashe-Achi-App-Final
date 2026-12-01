import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
///
/// On web, flutter_secure_storage keeps its AES key in localStorage anyway and
/// its parallel writes can race on key creation (later reads then throw), so
/// web uses plain SharedPreferences.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _kAccess = 'pashe_access_token_v2';
  static const _kRefresh = 'pashe_refresh_token_v2';
  static const _kSession = 'pashe_session_id_v2';
  static const _kExpiresAt = 'pashe_access_expires_at_v2';
  static const _keys = [_kAccess, _kRefresh, _kSession, _kExpiresAt];

  final FlutterSecureStorage _storage;
  AuthTokens? _cache;

  Future<String?> _get(String key) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    }
    return _storage.read(key: key);
  }

  Future<void> _set(String key, String value) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
      return;
    }
    await _storage.write(key: key, value: value);
  }

  Future<void> _remove(String key) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
      return;
    }
    await _storage.delete(key: key);
  }

  @override
  Future<AuthTokens?> read() async {
    if (_cache != null) return _cache;
    String? access, refresh, session, expRaw;
    try {
      access = await _get(_kAccess);
      refresh = await _get(_kRefresh);
      session = await _get(_kSession);
      expRaw = await _get(_kExpiresAt);
    } catch (_) {
      await clear();
      return null;
    }
    if (access == null || refresh == null || session == null || expRaw == null) {
      return null;
    }
    final exp = DateTime.tryParse(expRaw);
    if (exp == null) return null;
    return _cache = AuthTokens(
      accessToken: access,
      refreshToken: refresh,
      sessionId: session,
      expiresAt: exp.toUtc(),
    );
  }

  @override
  Future<void> write(AuthTokens tokens) async {
    _cache = tokens;
    await _set(_kAccess, tokens.accessToken);
    await _set(_kRefresh, tokens.refreshToken);
    await _set(_kSession, tokens.sessionId);
    await _set(_kExpiresAt, tokens.expiresAt.toUtc().toIso8601String());
  }

  @override
  Future<void> clear() async {
    _cache = null;
    for (final key in _keys) {
      try {
        await _remove(key);
      } catch (_) {}
    }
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
