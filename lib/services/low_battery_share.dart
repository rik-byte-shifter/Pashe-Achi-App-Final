import 'package:battery_plus/battery_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/logger.dart';
import 'safe_timer_service.dart';
import 'sos_service.dart';

/// When opted in and battery is critical during an active safe timer / SOS share,
/// refresh the live share once. Never auto-starts SOS.
class LowBatteryShare {
  LowBatteryShare._();
  static final LowBatteryShare instance = LowBatteryShare._();

  bool _armed = false;

  Future<void> start() async {
    if (_armed) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('low_battery_share_opt_in') != true) return;
    _armed = true;
    Battery().onBatteryStateChanged.listen((_) async {
      try {
        final level = await Battery().batteryLevel;
        if (level > 5) return;
        if (!SafeTimerService.instance.isActive && SosService.instance.activeShareToken == null) {
          return;
        }
        await SosService.instance.refreshShareLocation();
      } catch (error, stack) {
        appLog('Low battery share failed', error, stack);
      }
    });
  }
}
