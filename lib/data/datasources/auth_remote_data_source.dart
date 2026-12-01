import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../models/auth_user.dart';

class AuthRemoteDataSource {
  AuthRemoteDataSource(this._client);

  final ApiClient _client;

  Future<AuthSessionResult> register({
    required String email,
    required String password,
    required String displayName,
    String preferredLanguage = 'en',
    Map<String, dynamic>? device,
  }) async {
    final data = await _client.post<Map<String, dynamic>>(
      ApiConfig.authRegister,
      data: {
        'email': email,
        'password': password,
        'display_name': displayName,
        'preferred_language': preferredLanguage,
        if (device != null) 'device': device,
      },
    );
    return AuthSessionResult.fromJson(data);
  }

  Future<AuthSessionResult> login({
    required String email,
    required String password,
    Map<String, dynamic>? device,
  }) async {
    final data = await _client.post<Map<String, dynamic>>(
      ApiConfig.authLogin,
      data: {
        'email': email,
        'password': password,
        if (device != null) 'device': device,
      },
    );
    return AuthSessionResult.fromJson(data);
  }

  Future<AuthSessionResult> googleLogin({
    String? idToken,
    String? accessToken,
    Map<String, dynamic>? device,
  }) async {
    final data = await _client.post<Map<String, dynamic>>(
      ApiConfig.authGoogle,
      data: {
        if (idToken != null && idToken.isNotEmpty) 'id_token': idToken,
        if (accessToken != null && accessToken.isNotEmpty) 'access_token': accessToken,
        if (device != null) 'device': device,
      },
    );
    return AuthSessionResult.fromJson(data);
  }

  Future<AuthUser> me() async {
    final data = await _client.get<Map<String, dynamic>>(ApiConfig.authMe);
    return AuthUser.fromJson(data);
  }

  Future<void> logout() async {
    await _client.post<Map<String, dynamic>>(ApiConfig.authLogout);
  }

  Future<void> logoutAll() async {
    await _client.post<Map<String, dynamic>>(ApiConfig.authLogoutAll);
  }

  Future<void> forgotPassword(String email) async {
    await _client.post<Map<String, dynamic>>(
      ApiConfig.authForgotPassword,
      data: {'email': email},
    );
  }

  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _client.post<Map<String, dynamic>>(
      ApiConfig.authResetPassword,
      data: {'token': token, 'new_password': newPassword},
    );
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _client.post<Map<String, dynamic>>(
      ApiConfig.authChangePassword,
      data: {'current_password': currentPassword, 'new_password': newPassword},
    );
  }

  Future<void> verifyEmail(String token) async {
    await _client.post<Map<String, dynamic>>(
      ApiConfig.authVerifyEmail,
      data: {'token': token},
    );
  }
}
