import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../core/di/backend_locator.dart';
import '../core/logger.dart';
import '../core/network/api_error.dart';
import '../core/network/server_config.dart';
import '../data/models/auth_user.dart';

class AuthService {
  /// Google only accepts pre-registered web origins, so tunnel-hosted web builds hide it
  /// unless `--dart-define=GOOGLE_WEB_SIGNIN=true` is passed or running on localhost.
  static const bool _googleOnWeb = bool.fromEnvironment('GOOGLE_WEB_SIGNIN');
  static bool get googleSignInAvailable =>
      !kIsWeb || _googleOnWeb || Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1';

  static const String _webClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '518062284479-8lqdmtdt5a7d2fgjcd6d86r1a8b8ad7c.apps.googleusercontent.com',
  );

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: kIsWeb ? _webClientId : null,
    serverClientId: kIsWeb ? null : _webClientId,
  );
  final _repo = BackendLocator.instance.authRepository;

  AuthUser? get currentUser => _repo.currentUser;
  Stream<AuthUser?> get authStateChanges => _repo.authStateChanges;

  /// Re-discovers the backend once if it moved (e.g. a restarted tunnel), then retries.
  Future<T> _withServerRetry<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.kind != ApiErrorKind.serverUnreachable && e.kind != ApiErrorKind.timeout) rethrow;
      if (!await ServerConfig.resolve()) rethrow;
      return call();
    }
  }

  Future<AuthUser?> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    return _withServerRetry(() => _repo.login(email: email.trim().toLowerCase(), password: password));
  }

  Future<AuthUser?> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String name,
  }) {
    return _withServerRetry(
      () => _repo.register(email: email.trim().toLowerCase(), password: password, displayName: name.trim()),
    );
  }

  Future<AuthUser?> signInWithGoogle() async {
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;
      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken ?? '';
      final accessToken = googleAuth.accessToken ?? '';
      if (idToken.isEmpty && accessToken.isEmpty) {
        throw Exception('Google Sign-In did not return an ID token');
      }
      return await _withServerRetry(
        () => _repo.loginWithGoogleIdToken(idToken, accessToken: accessToken.isNotEmpty ? accessToken : null),
      );
    } catch (e) {
      appLog('Google Sign-In Error: $e');
      rethrow;
    }
  }

  Future<void> sendPasswordResetEmail(String email) =>
      _withServerRetry(() => _repo.requestPasswordReset(email.trim().toLowerCase()));

  Future<void> resetPasswordWithCode({required String code, required String newPassword}) =>
      _withServerRetry(() => _repo.resetPassword(token: code.trim(), newPassword: newPassword));

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await _repo.logout();
  }

  Future<void> deleteAccount() async {
    await BackendLocator.instance.apiClient.delete<Map<String, dynamic>>('/users/me');
    await _repo.logout();
  }

  Future<void> updatePassword(String currentPassword, String newPassword) =>
      _repo.changePassword(currentPassword: currentPassword, newPassword: newPassword);
}
