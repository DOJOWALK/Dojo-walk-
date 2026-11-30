import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import '../services/walk_notification_service.dart';

@immutable
class WalkCustomer {
  const WalkCustomer({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.petName,
    required this.breed,
    required this.age,
    required this.notes,
    required this.fee,
    required this.days,
    required this.time,
    this.eveningTime = '',
    this.walkSession = 'morning',
    required this.durationMinutes,
    required this.active,
  });

  final String id, name, phone, address, petName, breed, notes, time, eveningTime, walkSession;
  List<String> get scheduleTimes => walkSession == 'both'
      ? [time, eveningTime]
      : walkSession == 'evening' ? [time] : [time];
  final int age, fee, durationMinutes;
  final List<int> days;
  final bool active;

  WalkCustomer copyWith({
    String? name, String? phone, String? address, String? petName,
    String? breed, String? notes, int? age, int? fee, List<int>? days,
    String? time, String? eveningTime, String? walkSession, int? durationMinutes, bool? active,
  }) => WalkCustomer(
    id: id, name: name ?? this.name, phone: phone ?? this.phone,
    address: address ?? this.address, petName: petName ?? this.petName,
    breed: breed ?? this.breed, notes: notes ?? this.notes,
    age: age ?? this.age, fee: fee ?? this.fee, days: days ?? this.days,
    time: time ?? this.time, eveningTime: eveningTime ?? this.eveningTime,
    walkSession: walkSession ?? this.walkSession,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    active: active ?? this.active,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'phone': phone, 'address': address,
    'petName': petName, 'breed': breed, 'age': age, 'notes': notes,
    'fee': fee, 'days': days, 'time': time, 'eveningTime': eveningTime,
    'walkSession': walkSession,
    'durationMinutes': durationMinutes, 'active': active,
  };

  factory WalkCustomer.fromJson(Map<String, dynamic> j) => WalkCustomer(
    id: j['id'] as String, name: j['name'] as String? ?? '',
    phone: j['phone'] as String? ?? '', address: j['address'] as String? ?? '',
    petName: j['petName'] as String? ?? '', breed: j['breed'] as String? ?? '',
    age: (j['age'] as num?)?.toInt() ?? 0, notes: j['notes'] as String? ?? '',
    fee: (j['fee'] as num?)?.toInt() ?? 0,
    days: (j['days'] as List? ?? const []).map((e) => (e as num).toInt()).toList(),
    time: j['time'] as String? ?? '07:00',
    eveningTime: j['eveningTime'] as String? ?? '',
    walkSession: j['walkSession'] as String? ??
        ((j['eveningTime'] as String? ?? '').trim().isNotEmpty ? 'both' : 'morning'),
    durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 30,
    active: j['active'] as bool? ?? true,
  );
}

@immutable
class WalkRecord {
  const WalkRecord({
    required this.id, required this.customerId, required this.customerName,
    required this.petName, required this.scheduledAt, required this.startedAt,
    this.finishedAt, this.durationSeconds = 0, this.distanceMeters = 0,
    this.notes = '', this.route = const [],
  });

  final String id, customerId, customerName, petName, notes;
  final DateTime scheduledAt, startedAt;
  final DateTime? finishedAt;
  final int durationSeconds;
  final double distanceMeters;
  final List<Map<String, double>> route;

  WalkRecord copyWith({DateTime? finishedAt, int? durationSeconds, double? distanceMeters, String? notes, List<Map<String, double>>? route}) =>
    WalkRecord(id: id, customerId: customerId, customerName: customerName,
      petName: petName, scheduledAt: scheduledAt, startedAt: startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      distanceMeters: distanceMeters ?? this.distanceMeters, notes: notes ?? this.notes, route: route ?? this.route);

  Map<String, dynamic> toJson() => {
    'id': id, 'customerId': customerId, 'customerName': customerName,
    'petName': petName, 'scheduledAt': scheduledAt.toIso8601String(),
    'startedAt': startedAt.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
    'durationSeconds': durationSeconds, 'distanceMeters': distanceMeters, 'notes': notes, 'route': route,
  };

  factory WalkRecord.fromJson(Map<String, dynamic> j) => WalkRecord(
    id: j['id'] as String, customerId: j['customerId'] as String,
    customerName: j['customerName'] as String? ?? '',
    petName: j['petName'] as String? ?? '',
    scheduledAt: DateTime.parse(j['scheduledAt'] as String),
    startedAt: DateTime.parse(j['startedAt'] as String),
    finishedAt: j['finishedAt'] == null ? null : DateTime.parse(j['finishedAt'] as String),
    durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 0,
    distanceMeters: (j['distanceMeters'] as num?)?.toDouble() ?? 0,
    notes: j['notes'] as String? ?? '',
    route: (j['route'] as List? ?? const []).map((e) => Map<String, double>.from((e as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())))).toList(),
  );
}

DateTime? _scheduledTime(DateTime day, String value) {
  final parts = value.trim().split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return DateTime(day.year, day.month, day.day, hour, minute);
}

class AppData extends ChangeNotifier {
  static const _customersKey = 'wmp_customers_v1';
  static const _walksKey = 'wmp_walks_v1';
  static const _activeKey = 'wmp_active_walk_v1';

  List<WalkCustomer> customers = [];
  List<WalkRecord> walks = [];
  WalkRecord? activeWalk;
  Future<void> _activeNotesWrite = Future<void>.value();
  Future<void> _saveQueue = Future<void>.value();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    customers = _decodeList(p.getString(_customersKey), WalkCustomer.fromJson);
    walks = _decodeList(p.getString(_walksKey), WalkRecord.fromJson);
    final active = p.getString(_activeKey);
    if (active != null) {
      try { activeWalk = WalkRecord.fromJson(jsonDecode(active) as Map<String, dynamic>); }
      catch (_) { activeWalk = null; }
    }
  }

  List<T> _decodeList<T>(String? raw, T Function(Map<String, dynamic>) fromJson) {
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) { return []; }
  }

  Future<void> _save() {
    // Serialize persistence writes so GPS points and note edits cannot race.
    _saveQueue = _saveQueue
        .catchError((Object error) {
          debugPrint('Previous app-data save failed: $error');
        })
        .then((_) async {
          final p = await SharedPreferences.getInstance();
          await p.setString(_customersKey,
              jsonEncode(customers.map((e) => e.toJson()).toList()));
          await p.setString(_walksKey,
              jsonEncode(walks.map((e) => e.toJson()).toList()));
          if (activeWalk == null) {
            await p.remove(_activeKey);
          } else {
            await p.setString(_activeKey, jsonEncode(activeWalk!.toJson()));
          }
          notifyListeners();
        });
    return _saveQueue;
  }

  Map<String, dynamic> exportBackup() => {
    'customers': customers.map((e) => e.toJson()).toList(),
    'walks': walks.map((e) => e.toJson()).toList(),
    'activeWalk': activeWalk?.toJson(),
  };

  Future<void> restoreBackup(Map<String, dynamic> backup) async {
    final nextCustomers = (backup['customers'] as List)
        .map((e) => WalkCustomer.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final nextWalks = (backup['walks'] as List)
        .map((e) => WalkRecord.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final active = backup['activeWalk'];
    final nextActive = active == null
        ? null
        : WalkRecord.fromJson(Map<String, dynamic>.from(active as Map));
    customers = nextCustomers;
    walks = nextWalks;
    activeWalk = nextActive;
    await _save();
    await WalkNotificationService.instance.sync(this);
  }

  Future<void> saveCustomer(WalkCustomer customer) async {
    final i = customers.indexWhere((e) => e.id == customer.id);
    if (i < 0) { customers = [...customers, customer]; }
    else { customers = [...customers]..[i] = customer; }
    await _save();
    await WalkNotificationService.instance.sync(this);
  }

  Future<void> setCustomerActive(String id, bool active) async {
    final i = customers.indexWhere((e) => e.id == id);
    if (i >= 0) { customers = [...customers]..[i] = customers[i].copyWith(active: active); await _save(); await WalkNotificationService.instance.sync(this); }
  }

  List<({WalkCustomer customer, DateTime at})> notificationCandidates({int daysAhead = 7}) {
    final now = DateTime.now();
    final result = <({WalkCustomer customer, DateTime at})>[];
    for (final customer in customers.where((e) => e.active)) {
      for (var offset = 0; offset < daysAhead; offset++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
        if (!customer.days.contains(day.weekday)) continue;
        final slots = customer.scheduleTimes;
        for (final slot in slots) {
          final at = _scheduledTime(day, slot);
          if (at == null) continue;
          final alreadyRecorded = walks.any((walk) => walk.customerId == customer.id &&
            walk.scheduledAt.year == at.year && walk.scheduledAt.month == at.month &&
            walk.scheduledAt.day == at.day && walk.scheduledAt.hour == at.hour &&
            walk.scheduledAt.minute == at.minute);
          final currentlyActive = activeWalk != null &&
            activeWalk!.customerId == customer.id &&
            activeWalk!.scheduledAt.year == at.year &&
            activeWalk!.scheduledAt.month == at.month &&
            activeWalk!.scheduledAt.day == at.day &&
            activeWalk!.scheduledAt.hour == at.hour &&
            activeWalk!.scheduledAt.minute == at.minute;
          if (!alreadyRecorded && !currentlyActive) {
            // Include today's past slots so a missed-start alert can appear when the app reopens.
            result.add((customer: customer, at: at));
          }
        }
      }
    }
    result.sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  List<({WalkCustomer customer, DateTime at})> upcoming({int daysAhead = 7}) {
    final now = DateTime.now();
    final result = <({WalkCustomer customer, DateTime at})>[];
    for (final c in customers.where((e) => e.active)) {
      for (var offset = 0; offset < daysAhead; offset++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
        if (!c.days.contains(day.weekday)) continue;
        final slots = c.scheduleTimes;
        for (final slot in slots) {
          final at = _scheduledTime(day, slot);
          if (at == null) continue;
          if (at.isBefore(now) && offset == 0) continue;
          final already = walks.any((w) => w.customerId == c.id &&
            w.scheduledAt.year == at.year && w.scheduledAt.month == at.month &&
            w.scheduledAt.day == at.day && w.scheduledAt.hour == at.hour &&
            w.scheduledAt.minute == at.minute);
          if (!already) result.add((customer: c, at: at));
        }
      }
    }
    result.sort((a,b) => a.at.compareTo(b.at));
    return result;
  }

  Future<void> updateActiveWalkNotes(String value) {
    final current = activeWalk;
    if (current == null) return Future<void>.value();
    activeWalk = current.copyWith(notes: value);
    _activeNotesWrite = _activeNotesWrite
        .catchError((Object error) {
          debugPrint('Previous live-walk note save failed: $error');
        })
        .then((_) => _save())
        .catchError((Object error) {
          debugPrint('Live-walk note save failed: $error');
        });
    return _activeNotesWrite;
  }

  Future<void> startWalk(WalkCustomer customer, DateTime scheduledAt) async {
    if (activeWalk != null) return;
    final now = DateTime.now();
    await WalkNotificationService.instance.cancelForWalk(customer, scheduledAt);
    activeWalk = WalkRecord(
      id: 'walk-${now.microsecondsSinceEpoch}', customerId: customer.id,
      customerName: customer.name, petName: customer.petName,
      scheduledAt: scheduledAt, startedAt: now,
    );
    await _save();
  }

  Future<void> addGpsPoint(double latitude, double longitude, double accuracy) async {
    final current = activeWalk;
    if (current == null) return;
    final points = [...current.route, {'lat': latitude, 'lon': longitude, 'accuracy': accuracy}];
    var distance = current.distanceMeters;
    if (current.route.isNotEmpty) {
      final last = current.route.last;
      final meters = Geolocator.distanceBetween(last['lat']!, last['lon']!, latitude, longitude);
      if (meters >= 2 && meters <= 100) distance += meters;
    }
    activeWalk = current.copyWith(route: points, distanceMeters: distance);
    await _save();
  }

  Future<void> finishWalk({String notes = ''}) async {
    await _activeNotesWrite;
    final current = activeWalk;
    if (current == null) return;
    final ended = DateTime.now();
    final done = current.copyWith(
      finishedAt: ended,
      durationSeconds: ended.difference(current.startedAt).inSeconds,
      notes: notes,
    );
    walks = [done, ...walks];
    activeWalk = null;
    await _save();
  }
}
).firstMatch(value.trim());
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return DateTime(day.year, day.month, day.day, hour, minute);
}

class AppData extends ChangeNotifier {
  static const _customersKey = 'wmp_customers_v1';
  static const _walksKey = 'wmp_walks_v1';
  static const _activeKey = 'wmp_active_walk_v1';

  List<WalkCustomer> customers = [];
  List<WalkRecord> walks = [];
  WalkRecord? activeWalk;
  Future<void> _activeNotesWrite = Future<void>.value();
  Future<void> _saveQueue = Future<void>.value();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    customers = _decodeList(p.getString(_customersKey), WalkCustomer.fromJson);
    walks = _decodeList(p.getString(_walksKey), WalkRecord.fromJson);
    final active = p.getString(_activeKey);
    if (active != null) {
      try { activeWalk = WalkRecord.fromJson(jsonDecode(active) as Map<String, dynamic>); }
      catch (_) { activeWalk = null; }
    }
  }

  List<T> _decodeList<T>(String? raw, T Function(Map<String, dynamic>) fromJson) {
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) { return []; }
  }

  Future<void> _save() {
    // Serialize persistence writes so GPS points and note edits cannot race.
    _saveQueue = _saveQueue
        .catchError((Object error) {
          debugPrint('Previous app-data save failed: $error');
        })
        .then((_) async {
          final p = await SharedPreferences.getInstance();
          await p.setString(_customersKey,
              jsonEncode(customers.map((e) => e.toJson()).toList()));
          await p.setString(_walksKey,
              jsonEncode(walks.map((e) => e.toJson()).toList()));
          if (activeWalk == null) {
            await p.remove(_activeKey);
          } else {
            await p.setString(_activeKey, jsonEncode(activeWalk!.toJson()));
          }
          notifyListeners();
        });
    return _saveQueue;
  }

  Map<String, dynamic> exportBackup() => {
    'customers': customers.map((e) => e.toJson()).toList(),
    'walks': walks.map((e) => e.toJson()).toList(),
    'activeWalk': activeWalk?.toJson(),
  };

  Future<void> restoreBackup(Map<String, dynamic> backup) async {
    final nextCustomers = (backup['customers'] as List)
        .map((e) => WalkCustomer.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final nextWalks = (backup['walks'] as List)
        .map((e) => WalkRecord.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final active = backup['activeWalk'];
    final nextActive = active == null
        ? null
        : WalkRecord.fromJson(Map<String, dynamic>.from(active as Map));
    customers = nextCustomers;
    walks = nextWalks;
    activeWalk = nextActive;
    await _save();
    await WalkNotificationService.instance.sync(this);
  }

  Future<void> saveCustomer(WalkCustomer customer) async {
    final i = customers.indexWhere((e) => e.id == customer.id);
    if (i < 0) { customers = [...customers, customer]; }
    else { customers = [...customers]..[i] = customer; }
    await _save();
    await WalkNotificationService.instance.sync(this);
  }

  Future<void> setCustomerActive(String id, bool active) async {
    final i = customers.indexWhere((e) => e.id == id);
    if (i >= 0) { customers = [...customers]..[i] = customers[i].copyWith(active: active); await _save(); await WalkNotificationService.instance.sync(this); }
  }

  List<({WalkCustomer customer, DateTime at})> notificationCandidates({int daysAhead = 7}) {
    final now = DateTime.now();
    final result = <({WalkCustomer customer, DateTime at})>[];
    for (final customer in customers.where((e) => e.active)) {
      for (var offset = 0; offset < daysAhead; offset++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
        if (!customer.days.contains(day.weekday)) continue;
        final slots = [customer.time, if (customer.eveningTime.trim().isNotEmpty) customer.eveningTime];
        for (final slot in slots) {
          final parts = slot.split(':');
          final at = DateTime(day.year, day.month, day.day,
            int.tryParse(parts.first) ?? 7,
            parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
          final alreadyRecorded = walks.any((walk) => walk.customerId == customer.id &&
            walk.scheduledAt.year == at.year && walk.scheduledAt.month == at.month &&
            walk.scheduledAt.day == at.day && walk.scheduledAt.hour == at.hour &&
            walk.scheduledAt.minute == at.minute);
          final currentlyActive = activeWalk != null &&
            activeWalk!.customerId == customer.id &&
            activeWalk!.scheduledAt.year == at.year &&
            activeWalk!.scheduledAt.month == at.month &&
            activeWalk!.scheduledAt.day == at.day &&
            activeWalk!.scheduledAt.hour == at.hour &&
            activeWalk!.scheduledAt.minute == at.minute;
          if (!alreadyRecorded && !currentlyActive) {
            // Include today's past slots so a missed-start alert can appear when the app reopens.
            result.add((customer: customer, at: at));
          }
        }
      }
    }
    result.sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  List<({WalkCustomer customer, DateTime at})> upcoming({int daysAhead = 7}) {
    final now = DateTime.now();
    final result = <({WalkCustomer customer, DateTime at})>[];
    for (final c in customers.where((e) => e.active)) {
      for (var offset = 0; offset < daysAhead; offset++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
        if (!c.days.contains(day.weekday)) continue;
        final slots = [c.time, if (c.eveningTime.trim().isNotEmpty) c.eveningTime];
        for (final slot in slots) {
          final parts = slot.split(':');
          final at = DateTime(day.year, day.month, day.day,
            int.tryParse(parts.first) ?? 7,
            parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
          if (at.isBefore(now) && offset == 0) continue;
          final already = walks.any((w) => w.customerId == c.id &&
            w.scheduledAt.year == at.year && w.scheduledAt.month == at.month &&
            w.scheduledAt.day == at.day && w.scheduledAt.hour == at.hour &&
            w.scheduledAt.minute == at.minute);
          if (!already) result.add((customer: c, at: at));
        }
      }
    }
    result.sort((a,b) => a.at.compareTo(b.at));
    return result;
  }

  Future<void> updateActiveWalkNotes(String value) {
    final current = activeWalk;
    if (current == null) return Future<void>.value();
    activeWalk = current.copyWith(notes: value);
    _activeNotesWrite = _activeNotesWrite
        .catchError((Object error) {
          debugPrint('Previous live-walk note save failed: $error');
        })
        .then((_) => _save())
        .catchError((Object error) {
          debugPrint('Live-walk note save failed: $error');
        });
    return _activeNotesWrite;
  }

  Future<void> startWalk(WalkCustomer customer, DateTime scheduledAt) async {
    if (activeWalk != null) return;
    final now = DateTime.now();
    await WalkNotificationService.instance.cancelForWalk(customer, scheduledAt);
    activeWalk = WalkRecord(
      id: 'walk-${now.microsecondsSinceEpoch}', customerId: customer.id,
      customerName: customer.name, petName: customer.petName,
      scheduledAt: scheduledAt, startedAt: now,
    );
    await _save();
  }

  Future<void> addGpsPoint(double latitude, double longitude, double accuracy) async {
    final current = activeWalk;
    if (current == null) return;
    final points = [...current.route, {'lat': latitude, 'lon': longitude, 'accuracy': accuracy}];
    var distance = current.distanceMeters;
    if (current.route.isNotEmpty) {
      final last = current.route.last;
      final meters = Geolocator.distanceBetween(last['lat']!, last['lon']!, latitude, longitude);
      if (meters >= 2 && meters <= 100) distance += meters;
    }
    activeWalk = current.copyWith(route: points, distanceMeters: distance);
    await _save();
  }

  Future<void> finishWalk({String notes = ''}) async {
    await _activeNotesWrite;
    final current = activeWalk;
    if (current == null) return;
    final ended = DateTime.now();
    final done = current.copyWith(
      finishedAt: ended,
      durationSeconds: ended.difference(current.startedAt).inSeconds,
      notes: notes,
    );
    walks = [done, ...walks];
    activeWalk = null;
    await _save();
  }
}
