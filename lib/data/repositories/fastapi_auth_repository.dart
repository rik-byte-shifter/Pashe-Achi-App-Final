import 'dart:async';

import '../../core/network/api_error.dart';
import '../datasources/auth_local_data_source.dart';
import '../datasources/auth_remote_data_source.dart';
import '../models/auth_user.dart';
import 'repositories.dart';

class FastApiAuthRepository implements AuthRepository {
  FastApiAuthRepository({
    required AuthRemoteDataSource remote,
    required AuthLocalDataSource local,
  })  : _remote = remote,
        _local = local;

  final AuthRemoteDataSource _remote;
  final AuthLocalDataSource _local;
  final _authController = StreamController<AuthUser?>.broadcast();

  AuthUser? _currentUser;

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get authStateChanges => _authController.stream;

  void _setUser(AuthUser? user) {
    _currentUser = user;
    if (!_authController.isClosed) {
      _authController.add(user);
    }
  }

  @override
  Future<AuthUser?> restoreSession() async {
    final tokens = await _local.readTokens();
    if (tokens == null) {
      _setUser(null);
      return null;
    }
    try {
      final user = await _remote.me();
      await _local.cacheUser(user);
      _setUser(user);
      return user;
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized || e.kind == ApiErrorKind.forbidden) {
        await _local.clearSession();
        _setUser(null);
        return null;
      }
      final cached = await _local.readAnyCachedUser();
      _setUser(cached);
      return cached;
    } catch (_) {
      final cached = await _local.readAnyCachedUser();
      _setUser(cached);
      return cached;
    }
  }

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    required String displayName,
    String preferredLanguage = 'en',
  }) async {
    final session = await _remote.register(
      email: email,
      password: password,
      displayName: displayName,
      preferredLanguage: preferredLanguage,
    );
    await _local.saveSession(session);
    _setUser(session.user);
    return session.user;
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    final session = await _remote.login(email: email, password: password);
    await _local.saveSession(session);
    _setUser(session.user);
    return session.user;
  }

  @override
  Future<AuthUser> loginWithGoogleIdToken(String idToken, {String? accessToken}) async {
    final session = await _remote.googleLogin(
      idToken: idToken.isNotEmpty ? idToken : null,
      accessToken: accessToken,
    );
    await _local.saveSession(session);
    _setUser(session.user);
    return session.user;
  }

  @override
  Future<void> logout() async {
    try {
      await _remote.logout();
    } finally {
      await _local.clearSession();
      _setUser(null);
    }
  }

  @override
  Future<void> logoutAll() async {
    try {
      await _remote.logoutAll();
    } finally {
      await _local.clearSession();
      _setUser(null);
    }
  }

  @override
  Future<void> requestPasswordReset(String email) => _remote.forgotPassword(email);

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) =>
      _remote.resetPassword(token: token, newPassword: newPassword);

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _remote.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    await _local.clearSession();
    _setUser(null);
  }

  @override
  Future<void> verifyEmail(String token) => _remote.verifyEmail(token);

  Future<void> handleSessionExpired() async {
    await _local.clearSession();
    _setUser(null);
  }

  void dispose() {
    _authController.close();
  }
}
