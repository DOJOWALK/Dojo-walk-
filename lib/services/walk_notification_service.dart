import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_data.dart';
import '../data/app_repository.dart';
import '../data/walk_status_engine.dart';
import '../utils/business_time.dart';

class WalkNotificationService {
  WalkNotificationService._();
  static final WalkNotificationService instance = WalkNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> initialize() async {
    if (_ready) return;
    BusinessTime.initialize();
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
      '${customer.id}_${customer.bookingId}_${at.year}_${at.month}_${at.day}_${at.hour}_${at.minute}';

  NotificationDetails get _details => const NotificationDetails(
    android: AndroidNotificationDetails(
      'walk_reminders',
      'Walk reminders',
      channelDescription: 'Important late and missed walk alerts',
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
    final when = BusinessTime.parse(BusinessTime.serialize(scheduledAt));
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
    // One-time cleanup of legacy schedules from the previous notification system.
    // Due important alerts are reconstructed below during this same sync.
    if (!(prefs.getBool('wmp_walk_notification_v2_initialized') ?? false)) {
      await _plugin.cancelAll();
      await prefs.setBool('wmp_walk_notification_v2_initialized', true);
    }

    // Reconcile only notifications owned by this service. Avoid cancelAll() on
    // later syncs so an important alert already visible in the tray is preserved.
    final previousIds = (prefs.getStringList('wmp_walk_notification_ids') ?? const <String>[])
        .map(int.tryParse).whereType<int>().toSet();
    final desiredIds = <int>{};

    Future<void> showOnce({
      required int id,
      required String sentKey,
      required String title,
      required String body,
      required String payload,
    }) async {
      if (prefs.getBool(sentKey) ?? false) return;
      await _plugin.show(id, title, body, _details, payload: payload);
      await prefs.setBool(sentKey, true);
    }

    for (final item in AppRepository.instance.notificationCandidates(data, daysAhead: 7)) {
      final customer = item.customer;
      final at = item.at;
      final key = _key(customer, at);
      final lateAt = at.add(walkLateThreshold);
      final missedAt = WalkStatusEngine.startDeadlineAt(at).add(const Duration(seconds: 1));
      final pet = customer.petName.isEmpty ? customer.name : customer.petName;
      final lateId = _id(key, 1);
      final missedId = _id(key, 2);
      final now = BusinessTime.now();

      // Recover due alerts when the app was closed. Do not send a separate
      // late alert once the session start deadline has passed.
      if (missedAt.isAfter(now)) {
        if (lateAt.isAfter(now)) {
          await _scheduleReminder(
            id: lateId,
            title: 'Walk is late',
            body: '$pet • ${customer.name} की वॉक 5 मिनट से शुरू नहीं हुई है।',
            scheduledAt: lateAt,
            payload: key,
          );
        } else {
          await showOnce(
            id: lateId,
            sentKey: 'wmp_late_alert_sent_$key',
            title: 'Walk is late',
            body: '$pet • ${customer.name} की वॉक 5 मिनट से शुरू नहीं हुई है।',
            payload: key,
          );
        }
        desiredIds.add(lateId);
        await _scheduleReminder(
          id: missedId,
          title: 'Missed Walk',
          body: '$pet • ${customer.name} की वॉक की Session Deadline निकल गई।',
          scheduledAt: missedAt,
          payload: key,
        );
        desiredIds.add(missedId);
      } else {
        await showOnce(
          id: missedId,
          sentKey: 'wmp_missed_alert_sent_$key',
          title: 'Missed Walk',
          body: '$pet • ${customer.name} की वॉक शुरू नहीं हुई।',
          payload: key,
        );
        desiredIds.add(missedId);
      }
    }

    // Keep issued missed alerts alive across unrelated customer edits/Cloud refreshes.
    for (final walk in AppRepository.instance.missedWalkRecords(data)) {
      final key = '${walk.customerId}_${walk.bookingId}_${walk.scheduledAt.year}_${walk.scheduledAt.month}_${walk.scheduledAt.day}_${walk.scheduledAt.hour}_${walk.scheduledAt.minute}';
      final id = _id(key, 2);
      desiredIds.add(id);
      await showOnce(
        id: id,
        sentKey: 'wmp_missed_alert_sent_$key',
        title: 'Missed Walk',
        body: '${walk.petName.isEmpty ? walk.customerName : walk.petName} • ${walk.customerName} की वॉक मिस्ड हो गई।',
        payload: key,
      );
    }

    // Cancel only obsolete IDs previously managed by this service.
    for (final id in previousIds.difference(desiredIds)) {
      await _plugin.cancel(id);
    }
    await prefs.setStringList(
      'wmp_walk_notification_ids',
      desiredIds.map((id) => id.toString()).toList(),
    );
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
