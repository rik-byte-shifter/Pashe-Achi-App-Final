import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cross-isolate cancel flag for stealth SOS.
/// Notification action handlers (including background) write here;
/// the countdown loop polls it every second.
class StealthCancel {
  StealthCancel._();

  static const prefsKey = 'stealth_sos_cancel_requested';
  static const notificationId = 8801;

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefsKey, false);
  }

  static Future<void> request() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefsKey, true);
  }

  static Future<bool> isRequested() async {
    final prefs = await SharedPreferences.getInstance();
    // reload to see writes from the notification isolate
    await prefs.reload();
    return prefs.getBool(prefsKey) == true;
  }
}

/// Must be a top-level function for flutter_local_notifications background actions.
@pragma('vm:entry-point')
void stealthNotificationBackground(NotificationResponse response) {
  final action = response.actionId ?? '';
  final payload = response.payload ?? '';
  if (action == 'cancel_sos' || payload == 'cancel_sos') {
    // ignore: discarded_futures
    StealthCancel.request();
  }
}
