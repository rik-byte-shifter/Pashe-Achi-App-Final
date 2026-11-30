import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/logger.dart';
import '../main.dart';
import '../views/home/sos_screen.dart';
import 'notification_service.dart';
import 'sos_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

/// Local-only "I'll be home by X" timer. Never blocks SOS.
class SafeTimerService {
  SafeTimerService._();
  static final SafeTimerService instance = SafeTimerService._();

  Timer? _timer;
  DateTime? _deadline;

  DateTime? get deadline => _deadline;
  bool get isActive => _deadline != null && _deadline!.isAfter(DateTime.now());

  Future<void> start(Duration duration) async {
    await cancel(markSafe: false);
    _deadline = DateTime.now().add(duration);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('safe_timer_deadline_ms', _deadline!.millisecondsSinceEpoch);
    _arm();
  }

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt('safe_timer_deadline_ms');
    if (ms == null) return;
    _deadline = DateTime.fromMillisecondsSinceEpoch(ms);
    if (!isActive) {
      await prefs.remove('safe_timer_deadline_ms');
      _deadline = null;
      return;
    }
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    final deadline = _deadline;
    if (deadline == null) return;
    final wait = deadline.difference(DateTime.now());
    _timer = Timer(wait.isNegative ? Duration.zero : wait, _onExpire);
  }

  Future<void> _onExpire() async {
    try {
      await NotificationService.showManual(
        id: 91001,
        title: L10n.t('Are you OK?'),
        body: L10n.t('Your safe timer ended. Mark yourself safe, or open SOS.'),
      );
    } catch (error, stack) {
      appLog('Safe timer notification failed', error, stack);
    }
    final nav = appNavigatorKey.currentState;
    final dialogContext = appNavigatorKey.currentContext;
    if (nav == null || dialogContext == null || !dialogContext.mounted) return;
    final ok = await showDialog<bool>(
      context: dialogContext,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.t('Are you OK?')),
        content: Text(L10n.t('Your safe timer ended. Mark yourself safe, or open SOS.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L10n.t("I'm OK"))),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L10n.t('Open SOS'))),
        ],
      ),
    );
    if (ok == true) {
      await cancel(markSafe: true);
      return;
    }
    await cancel(markSafe: false);
    await nav.push(MaterialPageRoute(builder: (_) => SosScreen()));
  }

  Future<void> cancel({required bool markSafe}) async {
    _timer?.cancel();
    _timer = null;
    _deadline = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('safe_timer_deadline_ms');
    if (markSafe) {
      try {
        await SosService.instance.markSafe();
      } catch (error, stack) {
        appLog('Safe timer markSafe failed', error, stack);
      }
    }
  }
}
