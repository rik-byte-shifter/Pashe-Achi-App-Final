import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../core/di/backend_locator.dart';
import '../core/models/geo_types.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show Int64List;
import 'package:latlong2/latlong.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../core/feature_flags.dart';
import '../l10n/l10n.dart';
import 'women/circle_service.dart';
import '../core/logger.dart';
import '../views/home/circle_sos_detail_screen.dart';
import '../views/home/connections_screen.dart';
import '../views/home/map_screen.dart';
import '../views/home/notify_contacts_screen.dart';
import '../views/women/circle_screen.dart';
import 'stealth_cancel.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  static final AudioPlayer _notificationPlayer = AudioPlayer();
  static StreamSubscription? _authSubscription;
  static StreamSubscription? _inAppNotificationSubscription;
  static String? _currentInAppUserId;
  static GlobalKey<NavigatorState>? _navigatorKey;
  static final Map<String, DateTime> _recentNotificationKeys = {};

  /// Wired by [StealthSosService] so Cancel SOS works without a circular import.
  static void Function()? onStealthCancelSos;

  static FlutterLocalNotificationsPlugin get localPlugin => _localNotifications;

  // Initialize notifications
  static Future<void> initialize() async {
    if (!kIsWeb) {
      // Initialize local notifications
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const DarwinInitializationSettings initializationSettingsIOS =
          DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsIOS,
      );

      await _localNotifications.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
        onDidReceiveBackgroundNotificationResponse: stealthNotificationBackground,
      );

      // Create notification channel for Android
      final channel = AndroidNotificationChannel(
        'danger_alerts_channel',
        L10n.t('Danger Alerts'),
        description: L10n.t('Notifications for danger alerts and emergencies'),
        importance: Importance.high,
        playSound: true,
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(channel);
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          'stealth_confirm',
          'Stealth confirm',
          description: 'Cancellable stealth SOS countdown',
          importance: Importance.max,
        ),
      );
    }

    // Listen for in-app WebSocket notifications.
    _authSubscription?.cancel();
    _authSubscription = BackendLocator.instance.authRepository.authStateChanges.listen((user) {
      _bindInAppNotificationStream(user?.id);
    });
    _bindInAppNotificationStream(BackendLocator.instance.authRepository.currentUser?.id);
  }

  static void setNavigatorKey(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
  }

  static GlobalKey<NavigatorState>? get navigatorKey => _navigatorKey;

  // Play custom notification sound
  static Future<void> _playNotificationSound() async {
    try {
      appLog('🔔 Playing custom notification sound...');
      await _notificationPlayer.stop();
      await _notificationPlayer.setReleaseMode(ReleaseMode.stop);
      
      // Play the notification sound
      await _notificationPlayer.play(AssetSource('audio/notification_alert.mp3'), volume: 0.8);
      
      // Add haptic feedback
      HapticFeedback.mediumImpact();
      
      appLog('🔔 Notification sound played successfully');
    } catch (e) {
      appLog('❌ Error playing notification sound: $e');
      // Fallback to system sound
      try {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.mediumImpact();
      } catch (fallbackError) {
        appLog('❌ Fallback notification sound failed: $fallbackError');
        HapticFeedback.mediumImpact();
      }
    }
  }

  // Handle local notification tap / action buttons
  static void _onNotificationTapped(NotificationResponse response) {
    appLog(
      'Local notification tapped: action=${response.actionId} payload=${response.payload}',
    );
    final action = response.actionId ?? '';
    final payload = response.payload ?? '';
    if (action == 'cancel_sos' || payload == 'cancel_sos') {
      // Prefs flag is the reliable path across isolates; callback is best-effort.
      // ignore: discarded_futures
      StealthCancel.request();
      onStealthCancelSos?.call();
      return;
    }
    if (payload.isEmpty) return;
    try {
      final parsed = jsonDecode(payload);
      if (parsed is Map<String, dynamic>) {
        _navigateFromPayload(parsed);
      } else if (parsed is Map) {
        _navigateFromPayload(parsed.map((k, v) => MapEntry(k.toString(), v)));
      }
    } catch (_) {
      // Ignore invalid payloads safely.
    }
  }

  // Show local notification from backend payload
  static Future<void> _showLocalNotification({
    required String id,
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) async {
    if (kIsWeb) return;
    final isEmergencyAlert = data['type'] == 'emergency_alert' ||
        data['type'] == 'danger_alert' ||
        title.contains('SOS') ||
        title.contains('EMERGENCY');

    await _localNotifications.show(
      id.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'danger_alerts_channel',
          L10n.t('Danger Alerts'),
          channelDescription: L10n.t('Notifications for danger alerts and emergencies'),
          importance: isEmergencyAlert ? Importance.max : Importance.high,
          priority: isEmergencyAlert ? Priority.max : Priority.high,
          icon: '@mipmap/ic_launcher',
          color: const Color(0xFFFF0000),
          playSound: false,
          enableVibration: true,
          vibrationPattern: isEmergencyAlert
              ? Int64List.fromList([0, 500, 200, 500, 200, 500])
              : Int64List.fromList([0, 250, 250, 250]),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: false,
        ),
      ),
      payload: jsonEncode(data),
    );
  }

  // Send notification to specific user via FastAPI backend
  static Future<void> sendNotificationToUser({
    required String targetUserId,
    String? userToken,
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    try {
      final senderId = BackendLocator.instance.authRepository.currentUser?.id;
      if (senderId == null) {
        throw Exception('Sender not authenticated');
      }
      await BackendLocator.instance.apiClient.post<void>(
        '/notifications',
        data: {
          'target_user_id': targetUserId,
          'title': title,
          'body': body,
          'data': data ?? <String, dynamic>{},
        },
      );
      appLog('Queued notification for user: $targetUserId');
    } catch (e) {
      appLog('Error sending notification: $e');
    }
  }

  /// Notify trusted circle members via FastAPI backend.
  static Future<void> sendEmergencyAlert({
    required String alertTitle,
    required String alertMessage,
    required GeoPoint location,
    required String alertId,
    int severity = 4,
    double radiusKm = 5,
  }) async {
    if (FeatureFlags.instance.serverPushFanout) {
      return;
    }
    try {
      final me = BackendLocator.instance.authRepository.currentUser?.id;
      if (me == null) return;
      final circle = (await CircleService().members(me)).toSet();
      for (final member in circle) {
        if (member == me) continue;
        try {
          await sendNotificationToUser(
            targetUserId: member,
            title: '🚨 $alertTitle',
            body: alertMessage,
            data: {
              'type': 'emergency_alert',
              'alertId': alertId,
              'latitude': location.latitude.toString(),
              'longitude': location.longitude.toString(),
              'title': '🚨 $alertTitle',
              'body': alertMessage,
            },
          );
        } catch (error, stack) {
          appLog('Circle notify failed for $member', error, stack);
        }
      }
    } catch (e) {
      appLog('Error sending emergency alert: $e');
    }
  }

  static Future<void> scheduleNeutralReminder({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  }) async {
    tzdata.initializeTimeZones();
    await _localNotifications.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(at, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          'private_reminders',
          'Reminders',
          channelDescription: L10n.t('Private reminders with hidden lock-screen text'),
          importance: Importance.high,
          visibility: NotificationVisibility.secret,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> cancelReminder(int id) => _localNotifications.cancel(id);

  // Push token is no longer used (FastAPI WebSockets + local notifications).
  static Future<String?> getToken() async => null;

  // Subscribe to topic
  static Future<void> showStealthConfirm({
    required String title,
    required String body,
  }) async {
    await _showStealthConfirmInternal(
      title: title,
      body: body,
      fullScreenIntent: false,
      ongoing: true,
    );
  }

  /// Simpler notification if the primary style fails on some Android builds.
  static Future<void> showStealthConfirmFallback({
    required String title,
    required String body,
  }) async {
    await _showStealthConfirmInternal(
      title: title,
      body: body,
      fullScreenIntent: false,
      ongoing: false,
    );
  }

  static Future<void> _showStealthConfirmInternal({
    required String title,
    required String body,
    required bool fullScreenIntent,
    required bool ongoing,
  }) async {
    await _localNotifications.show(
      StealthCancel.notificationId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'stealth_confirm',
          'Stealth confirm',
          channelDescription: 'Cancellable stealth SOS countdown',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: fullScreenIntent,
          ongoing: ongoing,
          autoCancel: false,
          playSound: true,
          enableVibration: true,
          visibility: NotificationVisibility.public,
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction(
              'cancel_sos',
              L10n.t('Cancel SOS'),
              cancelNotification: true,
              showsUserInterface: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: 'cancel_sos',
    );
  }

  static Future<void> cancelStealthConfirm() =>
      _localNotifications.cancel(StealthCancel.notificationId);

  static Future<void> showManual({
    required int id,
    required String title,
    required String body,
  }) async {
    final android = AndroidNotificationDetails(
      'danger_alerts_channel',
      L10n.t('Danger Alerts'),
      channelDescription: L10n.t('Emergency and safety alerts'),
      importance: Importance.high,
      priority: Priority.high,
    );
    await _localNotifications.show(
      id,
      title,
      body,
      NotificationDetails(android: android),
    );
  }

  static Future<void> subscribeToTopic(String topic) async {
    try {
      await BackendLocator.instance.pushDeliveryProvider.startForegroundListener(topic);
      appLog('Subscribed to channel: $topic');
    } catch (e) {
      appLog('Error subscribing to channel: $e');
    }
  }

  // Unsubscribe from topic
  static Future<void> unsubscribeFromTopic(String topic) async {
    appLog('Unsubscribed from channel: $topic');
  }

  // Show local emergency notification (for testing or direct alerts)
  static Future<void> showEmergencyNotification({
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    try {
      // Play custom sound
      await _playNotificationSound();
      
      // Show notification
      await _localNotifications.show(
        DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'danger_alerts_channel',
            L10n.t('Danger Alerts'),
            channelDescription: L10n.t('Notifications for danger alerts and emergencies'),
            importance: Importance.max,
            priority: Priority.max,
            icon: '@mipmap/ic_launcher',
            color: const Color(0xFFFF0000),
            playSound: false, // We handle custom sound separately
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 500, 200, 500, 200, 500]),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: false,
          ),
        ),
        payload: data != null ? jsonEncode(data) : null,
      );
      
      appLog('🚨 Emergency notification shown with custom sound');
    } catch (e) {
      appLog('❌ Error showing emergency notification: $e');
    }
  }

  // Test notification sound (for debugging)
  static Future<void> testNotificationSound() async {
    await _playNotificationSound();
  }

  static void _bindInAppNotificationStream(String? userId) {
    if (_currentInAppUserId == userId && _inAppNotificationSubscription != null) {
      return;
    }

    _inAppNotificationSubscription?.cancel();
    final previousUserId = _currentInAppUserId;
    _currentInAppUserId = userId;
    final ws = BackendLocator.instance.wsClient;

    if (userId == null) {
      // ignore: discarded_futures
      ws.disconnect();
      return;
    }

    // Ensure WebSocket is connected (as this user) and subscribed to the personal channel.
    Future<void> start() async {
      if (previousUserId != null && previousUserId != userId) await ws.disconnect();
      ws.subscribe('user:$userId');
      await ws.connect();
    }

    // ignore: discarded_futures
    start();

    _inAppNotificationSubscription =
        BackendLocator.instance.wsClient.events.listen((wsEvent) async {
      final type = wsEvent.eventType;
      if (type != 'notification' &&
          type != 'emergency_alert' &&
          type != 'danger_alert' &&
          type != 'sos_alert' &&
          type != 'sos.acknowledged' &&
          type != 'connection_request' &&
          type != 'connection_accepted' &&
          type != 'circle_added') {
        return;
      }
      final event = wsEvent.data;
      final id = wsEvent.eventId.isNotEmpty
          ? wsEvent.eventId
          : (event['id'] ?? DateTime.now().millisecondsSinceEpoch).toString();
      final title = (event['title'] as String?) ?? 'Emergency alert';
      final body = (event['body'] as String?) ?? 'A nearby user reported danger.';
      final payloadData = (event['data'] is Map)
          ? Map<String, dynamic>.from(event['data'] as Map)
          : Map<String, dynamic>.from(event);
      final dedupeKey = _buildNotificationKey(
        messageId: id,
        alertId: payloadData['alertId']?.toString() ?? payloadData['alert_id']?.toString(),
        type: type,
      );
      if (_isDuplicateNotification(dedupeKey)) return;

      try {
        await _playNotificationSound();
      } catch (_) {}
      try {
        await _showLocalNotification(
          id: id,
          title: title,
          body: body,
          data: payloadData,
        );
      } catch (_) {}
      _showInAppAlert(type: type, title: title, body: body, data: payloadData);
    }, onError: (error) {
      appLog('In-app notification stream error: $error');
    });
  }

  static void _showInAppAlert({
    required String type,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    final context = _navigatorKey?.currentContext;
    if (context == null) return;
    final payload = {...data, if (data['type'] == null) 'type': type};
    if (type == 'sos_alert' || payload['type'] == 'sos_alert') {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.red.shade900,
          icon: const Icon(Icons.sos_rounded, color: Colors.white, size: 48),
          title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text(body, style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(L10n.t('Later'), style: const TextStyle(color: Colors.white70)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.red.shade900),
              onPressed: () {
                Navigator.pop(dialogContext);
                _navigateFromPayload(payload);
              },
              icon: const Icon(Icons.location_on),
              label: Text(L10n.t('View live location')),
            ),
          ],
        ),
      );
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('$title\n$body', maxLines: 3, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(label: L10n.t('Open'), onPressed: () => _navigateFromPayload(payload)),
      ),
    );
  }

  static void openFromData(Map<String, dynamic> payload) => _navigateFromPayload(payload);

  static void _navigateFromPayload(Map<String, dynamic> payload) {
    final nav = _navigatorKey?.currentState;
    if (nav == null) return;

    if (payload['type']?.toString() == 'notify_contacts') {
      final lat = double.tryParse(payload['latitude']?.toString() ?? '');
      final lng = double.tryParse(payload['longitude']?.toString() ?? '');
      if (lat == null || lng == null) return;
      nav.push(
        MaterialPageRoute(
          builder: (_) => NotifyContactsScreen(latitude: lat, longitude: lng),
        ),
      );
      return;
    }

    final payloadType = payload['type']?.toString();
    final sosEventId = payload['sos_event_id']?.toString();
    if (payloadType == 'sos_alert' && sosEventId != null && sosEventId.isNotEmpty) {
      nav.push(
        MaterialPageRoute(
          builder: (_) => CircleSosDetailScreen(sosId: sosEventId),
        ),
      );
      return;
    }
    if (payloadType == 'connection_request' || payloadType == 'connection_accepted') {
      nav.push(
        MaterialPageRoute(builder: (_) => const ConnectionsScreen()),
      );
      return;
    }
    if (payloadType == 'circle_added') {
      nav.push(
        MaterialPageRoute(builder: (_) => const CircleScreen()),
      );
      return;
    }

    final latText = payload['latitude']?.toString();
    final lngText = payload['longitude']?.toString();
    final alertId = payload['alertId']?.toString();
    final lat = latText != null ? double.tryParse(latText) : null;
    final lng = lngText != null ? double.tryParse(lngText) : null;
    final focus = (lat != null && lng != null) ? LatLng(lat, lng) : null;

    nav.push(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          focusLocation: focus,
          focusAlertId: alertId,
        ),
      ),
    );
  }

  static String _buildNotificationKey({
    String? messageId,
    String? alertId,
    String? type,
    String? senderId,
  }) {
    final safeAlertId = (alertId == null || alertId.isEmpty) ? '' : alertId;
    if (safeAlertId.isNotEmpty) {
      final safeType = (type == null || type.isEmpty) ? 'generic' : type;
      return '$safeType:$safeAlertId';
    }
    if (messageId != null && messageId.isNotEmpty) {
      return messageId;
    }
    final safeType = (type == null || type.isEmpty) ? 'generic' : type;
    final safeSender = (senderId == null || senderId.isEmpty) ? 'unknown' : senderId;
    return '$safeType:na:$safeSender';
  }

  static bool _isDuplicateNotification(String key) {
    final now = DateTime.now();
    _recentNotificationKeys.removeWhere(
      (_, time) => now.difference(time).inMinutes > 10,
    );
    if (_recentNotificationKeys.containsKey(key)) {
      return true;
    }
    _recentNotificationKeys[key] = now;
    return false;
  }
}