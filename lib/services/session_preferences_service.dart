import 'package:shared_preferences/shared_preferences.dart';

class SessionPreferencesService {
  static const String _rememberMeKey = 'remember_me';
  static const String _lastEmailKey = 'last_email';

  Future<bool> getRememberMe() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_rememberMeKey) ?? true;
  }

  Future<String> getLastEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastEmailKey) ?? '';
  }

  Future<void> saveLoginPreference({
    required bool rememberMe,
    required String email,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_rememberMeKey, rememberMe);

    if (rememberMe && email.trim().isNotEmpty) {
      await prefs.setString(_lastEmailKey, email.trim());
    } else {
      await prefs.remove(_lastEmailKey);
    }
  }
}
