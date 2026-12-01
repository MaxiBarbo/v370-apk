import 'dart:convert';

import 'v370_notification_preferences.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

enum V370ReminderType { pickup, repair, impediment, budget, personal, test }

class V370Notifications {
  V370Notifications._();

  static final instance = V370Notifications._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  Future<void>? _initialization;

  void Function(String?)? _onNotificationTap;

  void setNotificationTapHandler(void Function(String?) handler) {
    _onNotificationTap = handler;
  }

  Future<String?> getLaunchPayload() async {
    await initialize();

    final details = await _plugin.getNotificationAppLaunchDetails();

    if (details?.didNotificationLaunchApp != true) {
      return null;
    }

    return details?.notificationResponse?.payload;
  }

  String? orderCodeFromPayload(String? payload) {
    final raw = payload?.trim();

    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);

      if (decoded is Map) {
        final code = decoded['orderCode'] ?? decoded['code'];

        if (code is String && code.trim().isNotEmpty) {
          return code.trim();
        }

        return null;
      }

      if (decoded is String && decoded.trim().isNotEmpty) {
        return decoded.trim();
      }
    } on FormatException {
      // Admite también códigos de orden en texto plano.
    }

    return raw;
  }

  Future<void> initialize() {
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      tzdata.initializeTimeZones();

      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));

      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          _onNotificationTap?.call(response.payload);
        },
      );
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<bool> requestPermission() async {
    await initialize();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    return await android?.requestNotificationsPermission() ?? false;
  }

  Future<Map<String, dynamic>> _preferences() {
    return V370NotificationPreferences.instance.load();
  }

  bool _allowed(Map<String, dynamic> prefs, V370ReminderType type) {
    if (type == V370ReminderType.test) {
      return true;
    }

    if (prefs['enabled'] != true) {
      return false;
    }

    final key = switch (type) {
      V370ReminderType.pickup => 'pickupEnabled',
      V370ReminderType.repair => 'repairEnabled',
      V370ReminderType.impediment => 'impedimentEnabled',
      V370ReminderType.budget => 'budgetEnabled',
      V370ReminderType.personal => 'personalEnabled',
      V370ReminderType.test => 'enabled',
    };

    return prefs[key] == true;
  }

  bool _quietAt(Map<String, dynamic> prefs, tz.TZDateTime date) {
    if (prefs['quietEnabled'] != true) {
      return false;
    }

    final start = prefs['quietStartMinutes'] as int;
    final end = prefs['quietEndMinutes'] as int;
    final current = date.hour * 60 + date.minute;

    if (start == end) {
      return true;
    }

    if (start < end) {
      return current >= start && current < end;
    }

    return current >= start || current < end;
  }

  NotificationDetails _details(
    bool english,
    Map<String, dynamic> prefs,
    tz.TZDateTime date,
  ) {
    final quiet = _quietAt(prefs, date);

    final sound = !quiet && prefs['soundEnabled'] == true;
    final vibration = !quiet && prefs['vibrationEnabled'] == true;

    final mode = sound
        ? (vibration ? 'normal' : 'sound')
        : (vibration ? 'vibration' : 'silent');

    final channelName = switch (mode) {
      'normal' => english ? 'Workshop reminders' : 'Avisos del taller',
      'sound' => english ? 'Sound only' : 'Avisos con sonido',
      'vibration' => english ? 'Vibration only' : 'Avisos con vibración',
      _ => english ? 'Silent reminders' : 'Avisos silenciosos',
    };

    return NotificationDetails(
      android: AndroidNotificationDetails(
        'v370_reminders_v2_$mode',
        channelName,
        channelDescription: english
            ? 'Local workshop reminders'
            : 'Recordatorios locales del taller',
        importance: sound || vibration
            ? Importance.high
            : Importance.defaultImportance,
        priority: sound || vibration ? Priority.high : Priority.defaultPriority,
        playSound: sound,
        enableVibration: vibration,
        visibility: NotificationVisibility.private,
      ),
    );
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
    bool english = false,
    V370ReminderType type = V370ReminderType.test,
  }) async {
    await initialize();

    final prefs = await _preferences();

    if (!_allowed(prefs, type)) {
      return;
    }

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _details(
        english,
        prefs,
        tz.TZDateTime.now(tz.local),
      ),
      payload: payload,
    );
  }

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime date,
    String? payload,
    bool english = false,
    V370ReminderType type = V370ReminderType.test,
  }) async {
    await initialize();

    final scheduled = tz.TZDateTime.from(date, tz.local);

    if (!scheduled.isAfter(tz.TZDateTime.now(tz.local))) {
      throw ArgumentError('Invalid notification date');
    }

    final prefs = await _preferences();

    if (!_allowed(prefs, type)) {
      await cancel(id);
      return;
    }

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: _details(english, prefs, scheduled),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  Future<void> cancel(int id) async {
    await initialize();
    await _plugin.cancel(id: id);
  }

  Future<List<PendingNotificationRequest>> pending() async {
    await initialize();
    return _plugin.pendingNotificationRequests();
  }
}
