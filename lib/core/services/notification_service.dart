// ============================================================
// notification_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการ Push Notification ผ่าน FCM + flutter_local_notifications
//   ขอสิทธิ์, แสดงแจ้งเตือนตอนแอปเปิดอยู่, ส่งผู้ใช้ไปหน้า /notifications เมื่อแตะ
//   และสมัคร/ยกเลิก topic ตามพื้นที่ (alerts_<geohash4> เฉพาะเซลล์ของอุปกรณ์เอง)
//   ทุกการเรียก FCM ครอบ try/catch เพื่อไม่ให้แอปล่มเพราะการแจ้งเตือน
// ============================================================

import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Background FCM handler. Must be top-level; the system shows the
/// notification itself, so we only log.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  Logger().i('FCM background message: ${message.messageId}');
}

/// Push notification service (singleton).
class NotificationService {
  NotificationService._();

  /// Shared instance used by the whole app.
  static final NotificationService instance = NotificationService._();

  /// Set by the app (e.g. `(r) => router.push(r)`) to navigate on tap.
  /// Kept as a callback so this file does not depend on go_router.
  static void Function(String route)? _navigator;
  static String? _pendingRoute;

  static void Function(String route)? get navigator => _navigator;

  /// Assigning the navigator flushes a route stored by a cold-start tap that
  /// arrived before the router existed.
  static set navigator(void Function(String route)? nav) {
    _navigator = nav;
    final pending = _pendingRoute;
    if (nav != null && pending != null) {
      _pendingRoute = null;
      try {
        nav(pending);
      } catch (e) {
        Logger().w('Pending notification navigation failed', error: e);
      }
    }
  }

  /// SharedPreferences key of currently subscribed topics.
  static const topicsKey = 'fcm_topics_v1';

  /// Android channel for outbreak alerts.
  static const channelId = 'outbreak_alerts';

  final _logger = Logger();
  FirebaseMessaging? _messagingOverride;
  FlutterLocalNotificationsPlugin? _localOverride;
  bool _initialized = false;
  int _nextId = 0;
  final _subs = <StreamSubscription<dynamic>>[];

  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;
  FlutterLocalNotificationsPlugin get _local =>
      _localOverride ??= FlutterLocalNotificationsPlugin();

  /// Inject fakes in tests (and reset state).
  void configureForTest({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    bool initialized = true,
  }) {
    _messagingOverride = messaging;
    _localOverride = localNotifications;
    _initialized = initialized;
  }

  void _openRoute(String route) {
    final nav = _navigator;
    if (nav == null) {
      _pendingRoute = route;
      return;
    }
    try {
      nav(route);
    } catch (e) {
      _logger.w('Notification navigation failed', error: e);
    }
  }

  /// Request permission, set up local notifications and FCM listeners.
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await _messaging.requestPermission();

      const channel = AndroidNotificationChannel(
        channelId,
        'เตือนการระบาด',
        importance: Importance.high,
      );
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
          macOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (_) => _openRoute('/notifications'),
      );
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);

      _subs.add(FirebaseMessaging.onMessage.listen(_showForeground));
      _subs.add(
        FirebaseMessaging.onMessageOpenedApp
            .listen((_) => _openRoute('/notifications')),
      );
      final initial = await _messaging.getInitialMessage();
      if (initial != null) _openRoute('/notifications');
      _initialized = true;
      _logger.i('NotificationService initialized');
    } catch (e, st) {
      _logger.w('NotificationService init failed', error: e, stackTrace: st);
    }
  }

  /// Show a foreground FCM message as a local notification.
  Future<void> _showForeground(RemoteMessage m) async {
    try {
      final n = m.notification;
      await _local.show(
        id: _nextId++,
        title: n?.title,
        body: n?.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            'เตือนการระบาด',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        payload: '/notifications',
      );
    } catch (e) {
      _logger.w('Foreground notification failed', error: e);
    }
  }

  /// Subscribe to the device's own `alerts_<geohash4>` topic only (the alert
  /// fan-out already targets the centre cell plus neighbours), dropping any
  /// previously stored topic that is no longer needed.
  Future<void> subscribeToArea(String geohash4) async {
    if (!_initialized) await initialize();
    if (!_initialized) {
      _logger.w('NotificationService not initialized — skipping subscribe');
      return;
    }
    try {
      final wanted = <String>{'alerts_$geohash4'};
      final prefs = await SharedPreferences.getInstance();
      final old = (prefs.getStringList(topicsKey) ?? const <String>[]).toSet();
      for (final t in old.difference(wanted)) {
        await _guard(() => _messaging.unsubscribeFromTopic(t));
      }
      for (final t in wanted.difference(old)) {
        await _guard(() => _messaging.subscribeToTopic(t));
      }
      await prefs.setStringList(topicsKey, wanted.toList());
    } catch (e) {
      _logger.w('subscribeToArea failed', error: e);
    }
  }

  /// Unsubscribe from every stored topic (call on sign-out).
  Future<void> unsubscribeAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final old = prefs.getStringList(topicsKey) ?? const <String>[];
      for (final t in old) {
        await _guard(() => _messaging.unsubscribeFromTopic(t));
      }
      await prefs.remove(topicsKey);
    } catch (e) {
      _logger.w('unsubscribeAll failed', error: e);
    }
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      _logger.w('FCM call failed', error: e);
    }
  }
}
