import 'server_config.dart';

/// Central API configuration for Pashe Achi 2.0 FastAPI backend.
///
/// The server is resolved at runtime by [ServerConfig]; `--dart-define=API_BASE_URL=...`
/// and `--dart-define=WS_BASE_URL=...` still force a fixed server.
/// Never store API secrets or database credentials in this file.
class ApiConfig {
  ApiConfig._();

  static String get baseUrl => ServerConfig.apiBase;

  static String get wsBaseUrl => ServerConfig.wsBase;

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 20);
  static const Duration sendTimeout = Duration(seconds: 20);

  // Auth endpoints
  static const String authRegister = '/auth/register';
  static const String authLogin = '/auth/login';
  static const String authGoogle = '/auth/google';
  static const String authRefresh = '/auth/refresh';
  static const String authLogout = '/auth/logout';
  static const String authLogoutAll = '/auth/logout-all';
  static const String authMe = '/auth/me';
  static const String authSessions = '/auth/sessions';
  static const String authChangePassword = '/auth/change-password';
  static const String authForgotPassword = '/auth/forgot-password';
  static const String authResetPassword = '/auth/reset-password';
  static const String authVerifyEmail = '/auth/verify-email';
  static const String authResendVerification = '/auth/resend-verification';
}
