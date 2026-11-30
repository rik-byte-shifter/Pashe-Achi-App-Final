import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleController extends ChangeNotifier {
  LocaleController._();
  static final LocaleController instance = LocaleController._();

  Locale _locale = const Locale('bn');
  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('app_language');
    if (code == 'en' || code == 'bn') {
      _locale = Locale(code!);
      notifyListeners();
      return;
    }
    final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    _locale = Locale(device == 'en' ? 'en' : 'bn');
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    _locale = Locale(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_language', code);
    notifyListeners();
  }

  Future<void> toggle() => setLanguage(_locale.languageCode == 'bn' ? 'en' : 'bn');
}
