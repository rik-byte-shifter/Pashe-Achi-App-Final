class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.preferredLanguage = 'en',
    this.emailVerified = false,
    this.roles = const ['user'],
    this.createdAt,
  });

  final String id;
  final String? email;
  final String displayName;
  final String preferredLanguage;
  final bool emailVerified;
  final List<String> roles;
  final DateTime? createdAt;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id']?.toString() ?? '',
      email: json['email'] as String?,
      displayName: json['display_name'] as String? ?? '',
      preferredLanguage: json['preferred_language'] as String? ?? 'en',
      emailVerified: json['email_verified'] == true,
      roles: List<String>.from(json['roles'] as List? ?? const ['user']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

class AuthSessionResult {
  const AuthSessionResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.sessionId,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final String sessionId;
  final AuthUser user;

  factory AuthSessionResult.fromJson(Map<String, dynamic> json) {
    return AuthSessionResult(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 900,
      sessionId: json['session_id']?.toString() ?? '',
      user: AuthUser.fromJson(Map<String, dynamic>.from(json['user'] as Map)),
    );
  }
}
