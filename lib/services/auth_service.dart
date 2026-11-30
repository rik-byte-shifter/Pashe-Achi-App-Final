import 'package:google_sign_in/google_sign_in.dart';

import '../core/di/backend_locator.dart';
import '../core/logger.dart';
import '../data/models/auth_user.dart';

class AuthService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: const String.fromEnvironment(
      'GOOGLE_WEB_CLIENT_ID',
      defaultValue: '518062284479-8lqdmtdt5a7d2fgjcd6d86r1a8b8ad7c.apps.googleusercontent.com',
    ),
  );
  final _repo = BackendLocator.instance.authRepository;

  AuthUser? get currentUser => _repo.currentUser;
  Stream<AuthUser?> get authStateChanges => _repo.authStateChanges;

  Future<AuthUser?> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return _repo.login(email: email, password: password);
  }

  Future<AuthUser?> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String name,
  }) async {
    return _repo.register(email: email, password: password, displayName: name);
  }

  Future<AuthUser?> signInWithGoogle() async {
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;
      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google Sign-In did not return an ID token');
      }
      return await _repo.loginWithGoogleIdToken(idToken);
    } catch (e) {
      appLog('Google Sign-In Error: $e');
      rethrow;
    }
  }

  Future<void> sendPasswordResetEmail(String email) => _repo.requestPasswordReset(email);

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
