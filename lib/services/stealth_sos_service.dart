import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shake/shake.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/di/backend_locator.dart';
import '../core/logger.dart';
import 'ai/ai_consent.dart';
import 'ai/fall_detect.dart';
import 'ai/gesture_sos_service.dart';
import 'notification_service.dart';
import 'sos_service.dart';
import 'stealth_cancel.dart';
import 'women/scream_detector.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class StealthSosService {
  StealthSosService._();
  static final StealthSosService instance = StealthSosService._();

  final _auth = BackendLocator.instance.authRepository;

  GestureSosService? _gesture;
  ShakeDetector? _shakeDetector;
  ScreamDetector? _screamDetector;
  final _screamLevelController = StreamController<({double level, double confidence})>.broadcast();
  bool _gestureActive = false;
  bool _screamActive = false;
  bool _enabled = false;
  bool _isSending = false;
  bool _cancelled = false;
  bool _sendNow = false;
  DateTime? _lastTriggeredAt;
  DateTime? _fallCooldownUntil;
  DateTime? _screamCooldownUntil;
  DateTime? _patternWindowStart;
  int _shakeCountInWindow = 0;
  // ignore: unused_field - tracks fall prompt state for Are-you-OK flow
  FallPhase _fallPhase = FallPhase.idle;
  bool _dialogOpen = false;

  bool get isScreamActive => _screamActive;
  String get screamBackend => _screamDetector?.backend ?? 'tflite';
  Stream<({double level, double confidence})> get screamLevels => _screamLevelController.stream;

  Future<bool> setScreamEnabled(bool enabled) async {
    await AiConsent.instance.set('voiceTrigger', enabled);
    if (!enabled) {
      await _stopScream();
      return true;
    }
    if (kIsWeb) return false;
    NotificationService.onStealthCancelSos = cancelPending;
    await StealthCancel.clear();
    _cancelled = false;
    await _ensureScream();
    return _screamActive;
  }

  static const _cooldown = Duration(seconds: 4);
  static const _fallCooldown = Duration(seconds: 4);
  static const _patternWindow = Duration(seconds: 2);
  static const _requiredShakes = 3;
  static const shakeThresholdGravity = 3.0;

  Future<void> refreshFromPreferences() async {
    final user = _auth.currentUser;
    if (user == null) {
      stopListening();
      return;
    }
    try {
      await AiConsent.instance.load();
      final prefs = await SharedPreferences.getInstance();
      final shouldEnableShake = prefs.getBool('stealthShakeSosEnabled') ?? true;
      final shouldEnableGesture =
          AiConsent.instance.smartStealth || AiConsent.instance.fallDetect;
      final shouldEnableScream = !kIsWeb && AiConsent.instance.voiceTrigger;

      if (shouldEnableShake || shouldEnableGesture || shouldEnableScream) {
        NotificationService.onStealthCancelSos = cancelPending;
        await StealthCancel.clear();
        _cancelled = false;
      }

      if (shouldEnableGesture) {
        await _ensureGesture();
      } else {
        _gesture?.stop();
        _gesture = null;
        _gestureActive = false;
      }

      if (shouldEnableScream) {
        await _ensureScream();
      } else {
        await _stopScream();
      }

      if (shouldEnableShake) {
        _enabled = true;
        _shakeDetector ??= ShakeDetector.autoStart(
          shakeThresholdGravity: shakeThresholdGravity,
          onPhoneShake: (_) => _onPhoneShake(),
        );
      } else {
        _enabled = false;
        _shakeDetector?.stopListening();
        _shakeDetector = null;
      }

      if (!shouldEnableShake && !shouldEnableGesture && !shouldEnableScream) {
        stopListening();
      } else {
        appLog('Stealth/ML listening (shake=$_enabled, gesture=$_gestureActive, scream=$_screamActive)');
      }
    } catch (error, stack) {
      appLog('Stealth prefs refresh failed', error, stack);
    }
  }

  void stopListening() {
    _enabled = false;
    _gesture?.stop();
    _gesture = null;
    _gestureActive = false;
    // ignore: discarded_futures
    _stopScream();
    _shakeDetector?.stopListening();
    _shakeDetector = null;
    _cancelled = true;
    if (NotificationService.onStealthCancelSos == cancelPending) {
      NotificationService.onStealthCancelSos = null;
    }
    // ignore: discarded_futures
    NotificationService.cancelStealthConfirm();
  }

  Future<void> _ensureScream() async {
    if (kIsWeb || !AiConsent.instance.voiceTrigger) {
      await _stopScream();
      return;
    }
    if (_screamActive && _screamDetector != null) return;
    await _stopScream();
    final detector = ScreamDetector(
      onDetected: () {
        // ignore: discarded_futures
        _beginScreamPrompt();
      },
      onLevel: (level, confidence) {
        if (!_screamLevelController.isClosed) {
          _screamLevelController.add((level: level, confidence: confidence));
        }
      },
    );
    final started = await detector.start();
    if (started) {
      _screamDetector = detector;
      _screamActive = true;
      appLog('Always-on scream detection started (${detector.backend})');
    } else {
      await detector.stop();
      _screamDetector = null;
      _screamActive = false;
      appLog('Scream detection failed to start (microphone permission needed)');
    }
  }

  Future<void> _stopScream() async {
    _screamActive = false;
    final detector = _screamDetector;
    _screamDetector = null;
    if (detector != null) {
      await detector.stop();
    }
    if (!_screamLevelController.isClosed) {
      _screamLevelController.add((level: 0, confidence: 0));
    }
  }

  Future<void> _beginScreamPrompt() async {
    if (!_screamActive || _isSending) return;
    final now = DateTime.now();
    if (_screamCooldownUntil != null && now.isBefore(_screamCooldownUntil!)) return;
    if (_lastTriggeredAt != null && now.difference(_lastTriggeredAt!) < _cooldown) return;
    appLog('Starting global scream confirm prompt (300s / 5 min)');
    await _beginConfirm(
      source: 'scream',
      secondsOverride: 300,
      title: L10n.t('Are you OK?'),
      body: L10n.t(
        'Loud emergency voice/scream detected. Tap "I am OK" within 5 minutes, otherwise SOS will be sent to your emergency contacts.',
      ),
    );
  }

  Future<void> _ensureGesture() async {
    final wantGesture = AiConsent.instance.smartStealth || AiConsent.instance.fallDetect;
    if (!wantGesture) {
      _gesture?.stop();
      _gesture = null;
      _gestureActive = false;
      return;
    }
    if (_gestureActive && _gesture?.isRunning == true) return;
    _gesture?.stop();
    _gesture = GestureSosService(
      onSos: () {},
      onFall: (kind) {
        // ignore: discarded_futures
        _beginFallPrompt(kind: kind);
      },
    );
    _gestureActive = await _gesture!.start();
    if (!_gestureActive) {
      appLog('Physics fall monitor failed to start');
      _gesture = null;
    }
  }

  Future<void> _startListening() async {
    NotificationService.onStealthCancelSos = cancelPending;
    await StealthCancel.clear();
    _enabled = true;
    _cancelled = false;
    await _ensureGesture();

    if (_shakeDetector != null) return;
    _shakeDetector = ShakeDetector.autoStart(
      shakeThresholdGravity: shakeThresholdGravity,
      onPhoneShake: (_) => _onPhoneShake(),
    );
    appLog('Stealth listening (gesture=$_gestureActive)');
  }

  Future<void> _onPhoneShake() async {
    if (!_enabled || _isSending) return;
    final now = DateTime.now();
    if (_lastTriggeredAt != null && now.difference(_lastTriggeredAt!) < _cooldown) return;
    if (_patternWindowStart == null || now.difference(_patternWindowStart!) > _patternWindow) {
      _patternWindowStart = now;
      _shakeCountInWindow = 1;
      return;
    }
    _shakeCountInWindow += 1;
    if (_shakeCountInWindow < _requiredShakes) return;
    _patternWindowStart = null;
    _shakeCountInWindow = 0;
    await _beginConfirm(source: 'shake');
  }

  Future<int> _confirmSeconds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('stealth_confirm_seconds') ?? 5;
  }

  Future<void> _beginFallPrompt({String kind = 'fall'}) async {
    if (!_gestureActive) {
      appLog('Fall ignored: gesture monitor disabled');
      return;
    }
    if (_isSending) {
      appLog('Fall ignored: confirm already open');
      return;
    }
    final now = DateTime.now();
    if (_fallCooldownUntil != null && now.isBefore(_fallCooldownUntil!)) {
      appLog('Fall ignored: cooldown');
      return;
    }
    if (_lastTriggeredAt != null && now.difference(_lastTriggeredAt!) < _cooldown) {
      appLog('Fall ignored: general cooldown');
      return;
    }

    _fallPhase = FallPhase.askIfOk;
    final isCrash = kind == 'crash';
    appLog('Starting ${isCrash ? 'crash' : 'fall'} confirm prompt (300s / 5 min)');
    await _beginConfirm(
      source: 'fall',
      secondsOverride: 300,
      title: L10n.t('Are you OK?'),
      body: isCrash
          ? L10n.t('Possible crash or hard drop detected. Tap "I am OK" within 5 minutes, otherwise SOS will be sent to your emergency contacts.')
          : L10n.t('Possible fall or phone drop detected. Tap "I am OK" within 5 minutes, otherwise SOS will be sent to your emergency contacts.'),
    );
    _fallPhase = FallPhase.idle;
  }

  Future<void> _beginConfirm({
    required String source,
    int? secondsOverride,
    String? title,
    String? body,
  }) async {
    final activeForSource = source == 'fall'
        ? _gestureActive
        : source == 'scream'
            ? _screamActive
            : _enabled;
    if (!activeForSource || _isSending) return;
    final now = DateTime.now();
    if (source != 'fall' &&
        source != 'scream' &&
        _lastTriggeredAt != null &&
        now.difference(_lastTriggeredAt!) < _cooldown) {
      return;
    }
    _lastTriggeredAt = now;
    _isSending = true;
    _cancelled = false;
    _sendNow = false;
    await StealthCancel.clear();
    // Mute model only while the prompt is alive — not before UI is shown.
    if (source == 'fall') {
      _gesture?.suppressFor(const Duration(seconds: 25));
    }
    final seconds = secondsOverride ?? await _confirmSeconds();
    final confirmTitle = title ?? 'Sending SOS in $seconds s';
    final confirmBody = body ?? 'Tap Cancel SOS to stop.';
    var promptShown = false;
    try {
      if (seconds > 0) {
        try {
          await NotificationService.showStealthConfirm(
            title: confirmTitle,
            body: confirmBody,
          );
          promptShown = true;
        } catch (error, stack) {
          appLog('Stealth notification failed, trying fallback', error, stack);
          try {
            await NotificationService.showStealthConfirmFallback(
              title: confirmTitle,
              body: confirmBody,
            );
            promptShown = true;
          } catch (error2, stack2) {
            appLog('Stealth fallback notification failed', error2, stack2);
          }
        }
        _showCancelDialog(confirmTitle, confirmBody, seconds);
        promptShown = promptShown || _dialogOpen;
        if (source == 'fall') {
          // Cooldown starts only after we actually showed something.
          _fallCooldownUntil = DateTime.now().add(_fallCooldown);
        }

        for (var i = 0; i < seconds; i++) {
          if (_sendNow) break;
          if (await _shouldAbort(source: source)) {
            await _finishCancel();
            return;
          }
          if (i < 5) {
            HapticFeedback.vibrate();
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (!_sendNow && await _shouldAbort(source: source)) {
          await _finishCancel();
          return;
        }
        await NotificationService.cancelStealthConfirm();
        _dismissCancelDialog();
      }
      final result = await SosService.instance.send(isStealth: true);
      if (result is SosFailed) {
        appLog('Stealth SOS failed: ${result.reason}');
        await NotificationService.showEmergencyNotification(
          title: L10n.t('SOS not sent'),
          body: result.reason,
        );
      } else if (result is SosQueuedOffline) {
        await NotificationService.showEmergencyNotification(
          title: L10n.t('SOS queued'),
          body: 'Will send when online. Call 999 if you can.',
          data: {
            'type': 'notify_contacts',
            'latitude': result.latitude.toString(),
            'longitude': result.longitude.toString(),
          },
        );
      }
    } catch (error, stack) {
      appLog('Stealth SOS error', error, stack);
    } finally {
      _isSending = false;
      _dismissCancelDialog();
      if (source == 'fall') {
        _fallCooldownUntil = DateTime.now().add(_fallCooldown);
        _gesture?.suppressFor(_fallCooldown);
        if (!promptShown) {
          // If UI never appeared, clear mute sooner so the user can retry.
          _fallCooldownUntil = DateTime.now().add(const Duration(seconds: 8));
          _gesture?.suppressFor(const Duration(seconds: 8));
        }
      } else if (source == 'scream') {
        _screamCooldownUntil = DateTime.now().add(_fallCooldown);
        _screamDetector?.resetTrigger();
      }
    }
  }

  Future<bool> _shouldAbort({String source = 'shake'}) async {
    final activeForSource = source == 'fall'
        ? _gestureActive
        : source == 'scream'
            ? _screamActive
            : _enabled;
    if (_cancelled || !activeForSource) return true;
    if (await StealthCancel.isRequested()) {
      _cancelled = true;
      return true;
    }
    return false;
  }

  Future<void> _finishCancel() async {
    await NotificationService.cancelStealthConfirm();
    _dismissCancelDialog();
    _lastTriggeredAt = DateTime.now();
    _fallCooldownUntil = DateTime.now().add(_fallCooldown);
    _screamCooldownUntil = DateTime.now().add(_fallCooldown);
    _gesture?.suppressFor(_fallCooldown);
    _screamDetector?.resetTrigger();
    appLog('Stealth SOS cancelled by user');
  }

  void _showCancelDialog(String title, String body, int totalSeconds) {
    final nav = NotificationService.navigatorKey?.currentState;
    if (nav == null || _dialogOpen) {
      appLog('Fall dialog skipped (nav=${nav != null}, open=$_dialogOpen)');
      return;
    }
    final ctx = nav.overlay?.context ?? nav.context;
    _dialogOpen = true;
    var remaining = totalSeconds;
    Timer? countdownTimer;
    showDialog<void>(
      context: ctx,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (t) {
              if (remaining <= 1) {
                t.cancel();
                return;
              }
              remaining -= 1;
              if (context.mounted) {
                setLocal(() {});
              }
            });
            final mins = (remaining ~/ 60).toString().padLeft(2, '0');
            final secs = (remaining % 60).toString().padLeft(2, '0');
            return AlertDialog(
              backgroundColor: const Color(0xFF1E1E1E),
              title: Text(title, style: const TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(body, style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  Text(
                    'SOS countdown: $mins:$secs',
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    countdownTimer?.cancel();
                    cancelPending();
                    Navigator.of(context, rootNavigator: true).pop();
                  },
                  child: Text(
                    L10n.t('I am OK'),
                    style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold),
                  ),
                ),
                FilledButton(
                  onPressed: () {
                    countdownTimer?.cancel();
                    _sendNow = true;
                    Navigator.of(context, rootNavigator: true).pop();
                  },
                  child: Text(L10n.t('Send SOS now')),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(() {
      countdownTimer?.cancel();
      _dialogOpen = false;
    });
  }

  void _dismissCancelDialog() {
    final nav = NotificationService.navigatorKey?.currentState;
    if (nav != null && _dialogOpen) {
      final root = Navigator.of(nav.context, rootNavigator: true);
      if (root.canPop()) root.pop();
    }
    _dialogOpen = false;
  }

  /// Called from notification action / tap with payload cancel_sos / in-app dialog.
  void cancelPending() {
    _cancelled = true;
    // ignore: discarded_futures
    StealthCancel.request();
    // ignore: discarded_futures
    NotificationService.cancelStealthConfirm();
    _lastTriggeredAt = DateTime.now();
    _fallCooldownUntil = DateTime.now().add(_fallCooldown);
    _screamCooldownUntil = DateTime.now().add(_fallCooldown);
    _gesture?.suppressFor(_fallCooldown);
    _screamDetector?.resetTrigger();
    appLog('Stealth SOS cancelPending()');
  }

  /// Duress / disguise unlock path: send without the shake confirm window.
  Future<void> sendSilentSos() async {
    await _beginConfirm(
      source: 'duress',
      secondsOverride: 0,
      title: L10n.t('Sending SOS'),
      body: 'Silent SOS from disguise unlock.',
    );
  }
}
