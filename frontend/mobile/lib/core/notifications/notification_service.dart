import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static Timer? _timer;
  static bool _initialized = false;
  static bool _checking = false;
  static const String _shownKey = 'ym_shown_notification_ids';

  static Future<void> init() async {
    if (kIsWeb || _initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: initSettings);

      const channel = AndroidNotificationChannel(
        'yalla_match_updates',
        'Yalla Match Updates',
        description: 'Booking confirmations, payment status, and match updates',
        importance: Importance.max,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
      _initialized = true;
    } catch (_) {}
  }

  static void startPolling() {
    if (kIsWeb) return;
    _timer?.cancel();
    checkNow();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      checkNow();
    });
  }

  static void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> checkNow() async {
    if (kIsWeb || _checking) return;
    _checking = true;
    try {
      await init();
      final sessionId = await CustomerSession.getOrCreate();
      final res = await ApiService.getNotifications(
        customerSessionId: sessionId,
        limit: 20,
      );
      final rawList = (res['items'] as List<dynamic>? ?? const []);
      final items = rawList.whereType<Map<String, dynamic>>().toList();
      if (items.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final shown = (prefs.getStringList(_shownKey) ?? const []).toSet();
      var changed = false;

      for (final item in items.reversed) {
        final id = item['id']?.toString() ?? '';
        final isRead = item['isRead'] == true;
        if (id.isEmpty || isRead || shown.contains(id)) continue;

        final title = item['title']?.toString() ?? 'Yalla Match';
        final body = item['body']?.toString() ?? '';
        await _showLocal(id.hashCode & 0x7fffffff, title, body);
        shown.add(id);
        changed = true;
      }

      if (changed) {
        final trimmed = shown.length > 100
            ? shown.toList().sublist(shown.length - 100)
            : shown.toList();
        await prefs.setStringList(_shownKey, trimmed);
      }
    } catch (_) {
    } finally {
      _checking = false;
    }
  }

  static Future<void> _showLocal(int id, String title, String body) async {
    if (!_initialized) return;
    const androidDetails = AndroidNotificationDetails(
      'yalla_match_updates',
      'Yalla Match Updates',
      channelDescription:
          'Booking confirmations, payment status, and match updates',
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const details = NotificationDetails(android: androidDetails);
    await _plugin.show(id: id, title: title, body: body, notificationDetails: details);
  }
}
