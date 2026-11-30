import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
    // Walk Manager Pro currently targets India-local schedules.
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    _ready = true;
  }

  int _id(String value, int suffix) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return (hash + suffix) & 0x7fffffff;
  }

  Future<void> sync(AppData data) async {
    await initialize();
    // Refresh the next seven days. IDs are deterministic so edits replace old alarms.
    for (final item in data.upcoming(daysAhead: 7)) {
      final customer = item.customer;
      final at = item.at;
      final key = '${customer.id}_${at.year}_${at.month}_${at.day}_${at.hour}_${at.minute}';
      final reminderAt = at.subtract(const Duration(minutes: 30));
      final missedAt = at.add(const Duration(minutes: 10));
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'walk_reminders',
          'Walk reminders',
          channelDescription: 'Upcoming and not-yet-started walk alerts',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
      );

      if (reminderAt.isAfter(DateTime.now())) {
        await _plugin.zonedSchedule(
          _id(key, 1),
          'Walk in 30 minutes',
          '${customer.petName.isEmpty ? customer.name : customer.petName} • ${customer.name}',
          tz.TZDateTime.from(reminderAt, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: key,
        );
      }
      await _plugin.zonedSchedule(
        _id(key, 2),
        'Walk not started yet',
        '${customer.petName.isEmpty ? customer.name : customer.petName} की वॉक शुरू नहीं हुई है। ऐप खोलकर वॉक शुरू करें।',
        tz.TZDateTime.from(missedAt, tz.local),
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: key,
      );
    }
  }

  Future<void> cancelForWalk(WalkCustomer customer, DateTime at) async {
    await initialize();
    final key = '${customer.id}_${at.year}_${at.month}_${at.day}_${at.hour}_${at.minute}';
    await _plugin.cancel(_id(key, 1));
    await _plugin.cancel(_id(key, 2));
  }
}
