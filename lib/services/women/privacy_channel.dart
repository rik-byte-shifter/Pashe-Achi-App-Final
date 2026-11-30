import 'package:flutter/services.dart';

const _channel = MethodChannel('pashe/privacy');

/// Hides the app preview in Recents and blocks screenshots while a women-module screen is open.
Future<void> setSecureScreen(bool on) async {
  try {
    await _channel.invokeMethod('secure', {'on': on});
  } catch (_) {}
}
