import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/app_data.dart';

class WalkNotificationService {
  WalkNotificationService._();
  static final WalkNotificationService instance = WalkNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> initialize() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);
    _ready = true;
  }

  Future<void> requestPermissions() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
  }

  int _id(String value, int suffix) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return (hash + suffix) & 0x7fffffff;
  }

  String _key(WalkCustomer customer, DateTime at) =>
      '${customer.id}_${at.year}_${at.month}_${at.day}_${at.hour}_${at.minute}';

  NotificationDetails get _details => const NotificationDetails(
    android: AndroidNotificationDetails(
      'walk_reminders',
      'Walk reminders',
      channelDescription: 'Upcoming and not-yet-started walk alerts',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  Future<void> _scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    required String payload,
  }) async {
    final when = tz.TZDateTime.from(scheduledAt, tz.local);
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        when,
        _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (_) {
      // Exact-alarm access is optional. Keep reminders working with Android's
      // inexact scheduler rather than silently losing every reminder.
      try {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          when,
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      } catch (_) {
        // Notification delivery can still be unavailable if Android blocks it.
      }
    }
  }

  Future<void> sync(AppData data) async {
    try {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    // This service owns the app's scheduled reminders; rebuild them from current schedules.
    await _plugin.cancelAll();

    for (final item in data.notificationCandidates(daysAhead: 7)) {
      final customer = item.customer;
      final at = item.at;
      final key = _key(customer, at);
      final lateAt = at.add(const Duration(minutes: 15));
      final missedAt = at.add(const Duration(hours: 4));
      final pet = customer.petName.isEmpty ? customer.name : customer.petName;

      // Only send actionable alerts: late at +15 minutes and missed after
      // the same four-hour grace period used by AppData.
      if (lateAt.isAfter(DateTime.now())) {
        await _scheduleReminder(
          id: _id(key, 1),
          title: 'Walk is late',
          body: '$pet • ${customer.name} की वॉक 15 मिनट से शुरू नहीं हुई है।',
          scheduledAt: lateAt,
          payload: key,
        );
      }
      if (missedAt.isAfter(DateTime.now())) {
        await _scheduleReminder(
          id: _id(key, 2),
          title: 'Missed Walk',
          body: '$pet • ${customer.name} की वॉक 4 घंटे बाद भी शुरू नहीं हुई।',
          scheduledAt: missedAt,
          payload: key,
        );
      } else if (at.year == DateTime.now().year &&
          at.month == DateTime.now().month &&
          at.day == DateTime.now().day) {
        final sentKey = 'wmp_missed_alert_sent_$key';
        if (!(prefs.getBool(sentKey) ?? false)) {
          await _plugin.show(
            _id(key, 2),
            'Missed Walk',
            '$pet • ${customer.name} की वॉक शुरू नहीं हुई।',
            _details,
            payload: key,
          );
          await prefs.setBool(sentKey, true);
        }
      }
    }
    } catch (error) {
      // A denied Android permission must never prevent the main app from opening.
      // The permission setup screen lets the user retry after changing system settings.
    }
  }

  Future<bool> notificationsEnabled() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? true;
  }

  Future<bool> exactAlarmsEnabled() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? true;
  }

  Future<void> requestNotificationPermission() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
  }

  Future<void> requestExactAlarmPermission() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestExactAlarmsPermission();
  }

  Future<void> cancelForWalk(WalkCustomer customer, DateTime at) async {
    await initialize();
    final key = _key(customer, at);
    await _plugin.cancel(_id(key, 1));
    await _plugin.cancel(_id(key, 2));
  }
}
