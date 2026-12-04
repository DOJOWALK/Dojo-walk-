import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../services/walk_notification_service.dart';
import '../services/cloud_data_gateway.dart';
import '../utils/numeric_ids.dart';
import '../utils/business_time.dart';
import 'walk_status_engine.dart';
import 'schedule_engine.dart';
import 'booking_lifecycle_engine.dart';
import 'customer_booking_engine.dart';

const Duration walkLateThreshold = WalkStatusEngine.lateThreshold;

bool _sameBookingWalk(WalkRecord walk, WalkCustomer customer) =>
    walk.customerId == customer.id &&
    (walk.bookingId == customer.bookingId ||
      (walk.bookingId.isEmpty && customer.bookingId.startsWith('legacy-')));

bool isWalkLate(DateTime scheduledAt, DateTime now) =>
    WalkStatusEngine.isLate(scheduledAt, now);

bool isWalkStartWindowExpired(DateTime scheduledAt, DateTime now) =>
    WalkStatusEngine.isStartWindowExpired(scheduledAt, now);

DateTime walkStartAvailableAt(DateTime scheduledAt) =>
    WalkStatusEngine.startAvailableAt(scheduledAt);

bool canStartWalkAt(DateTime scheduledAt, DateTime now) =>
    WalkStatusEngine.canStart(scheduledAt, now);

@immutable
class CustomerPet {
  const CustomerPet({required this.id, required this.name, this.breed = '', this.age = 0, this.notes = ''});
  final String id, name, breed, notes;
  final int age;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'breed': breed, 'age': age, 'notes': notes};
  factory CustomerPet.fromJson(Map<String, dynamic> json) => CustomerPet(
    id: json['id']?.toString() ?? 'legacy-pet-${json['name']?.toString() ?? 'unknown'}',
    name: json['name']?.toString() ?? '', breed: json['breed']?.toString() ?? '',
    age: (json['age'] as num?)?.toInt() ?? 0, notes: json['notes']?.toString() ?? '',
  );
}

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
    this.billingPlan = 'monthly_both',
    this.sundaySession = 'off',
    this.customTimes = const [],
    this.scheduleOverrides = const [],
    this.bookingId = '',
    this.createdAt,
    this.updatedAt,
    this.pets = const [],
    this.addressFlat = '', this.addressSociety = '', this.addressArea = '', this.addressCity = '', this.addressPin = '',
    required this.durationMinutes,
    required this.active,
    this.isMakeUp = false,
    this.makeUpFor,
  });

  final String id, name, phone, address, petName, breed, notes, time, eveningTime, walkSession, billingPlan, sundaySession;
  final String addressFlat, addressSociety, addressArea, addressCity, addressPin;
  final List<CustomerPet> pets;
  List<CustomerPet> get customerPets => pets.isNotEmpty ? pets : [CustomerPet(id: 'legacy-pet-$id', name: petName, breed: breed, age: age, notes: notes)];
  final List<String> customTimes;
  final List<Map<String, dynamic>> scheduleOverrides;
  final String bookingId;
  final DateTime? createdAt, updatedAt;
  List<String> get scheduleTimes => customTimes.isNotEmpty ? customTimes : walkSession == 'both'
      ? [time, eveningTime]
      : walkSession == 'evening' ? [time] : [time];
  List<String> scheduleTimesFor(DateTime day) {
    final times = ScheduleEngine.scheduleTimesFor(
      day: day, customTimes: customTimes, sundaySession: sundaySession,
      walkSession: walkSession, time: time, eveningTime: eveningTime,
    );
    return ScheduleEngine.applyDateOverrides(times: times, day: day, overrides: scheduleOverrides);
  }
  final int age, fee, durationMinutes;
  final List<int> days;
  final bool active;
  final bool isMakeUp;
  final DateTime? makeUpFor;

  WalkCustomer copyWith({
    String? name, String? phone, String? address, String? petName,
    String? breed, String? notes, int? age, int? fee, List<int>? days,
    bool? isMakeUp, DateTime? makeUpFor,
    List<CustomerPet>? pets, String? addressFlat, String? addressSociety, String? addressArea, String? addressCity, String? addressPin,
    String? time, String? eveningTime, String? walkSession, String? billingPlan, String? sundaySession, List<String>? customTimes, List<Map<String, dynamic>>? scheduleOverrides, String? bookingId, int? durationMinutes, bool? active, DateTime? createdAt, DateTime? updatedAt,
  }) => WalkCustomer(
    id: id, name: name ?? this.name, phone: phone ?? this.phone,
    address: address ?? this.address, petName: petName ?? this.petName,
    breed: breed ?? this.breed, notes: notes ?? this.notes,
    pets: pets ?? this.pets, addressFlat: addressFlat ?? this.addressFlat,
    addressSociety: addressSociety ?? this.addressSociety, addressArea: addressArea ?? this.addressArea,
    addressCity: addressCity ?? this.addressCity, addressPin: addressPin ?? this.addressPin,
    age: age ?? this.age, fee: fee ?? this.fee, days: days ?? this.days,
    time: time ?? this.time, eveningTime: eveningTime ?? this.eveningTime,
    walkSession: walkSession ?? this.walkSession,
    billingPlan: billingPlan ?? this.billingPlan,
    sundaySession: sundaySession ?? this.sundaySession,
    customTimes: customTimes ?? this.customTimes,
    scheduleOverrides: scheduleOverrides ?? this.scheduleOverrides,
    bookingId: bookingId ?? this.bookingId,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    active: active ?? this.active,
    isMakeUp: isMakeUp ?? this.isMakeUp,
    makeUpFor: makeUpFor ?? this.makeUpFor,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'phone': phone, 'address': address,
    'addressFlat': addressFlat, 'addressSociety': addressSociety, 'addressArea': addressArea, 'addressCity': addressCity, 'addressPin': addressPin,
    'pets': customerPets.map((pet) => pet.toJson()).toList(),
    'petName': petName, 'breed': breed, 'age': age, 'notes': notes,
    'fee': fee, 'days': days, 'time': time, 'eveningTime': eveningTime,
    'walkSession': walkSession, 'billingPlan': billingPlan,
    'sundaySession': sundaySession, 'customTimes': customTimes,
    'scheduleOverrides': scheduleOverrides, 'bookingId': bookingId,
    'createdAt': createdAt == null ? null : BusinessTime.serialize(createdAt!),
    'updatedAt': updatedAt == null ? null : BusinessTime.serialize(updatedAt!),
    'durationMinutes': durationMinutes, 'active': active,
  };

  factory WalkCustomer.fromJson(Map<String, dynamic> j) => WalkCustomer(
    id: j['id'] as String, name: j['name'] as String? ?? '',
    phone: j['phone'] as String? ?? '', address: j['address'] as String? ?? '',
    addressFlat: j['addressFlat'] as String? ?? '', addressSociety: j['addressSociety'] as String? ?? '',
    addressArea: j['addressArea'] as String? ?? '', addressCity: j['addressCity'] as String? ?? '', addressPin: j['addressPin'] as String? ?? '',
    pets: (j['pets'] as List? ?? const []).whereType<Map>().map((e) => CustomerPet.fromJson(Map<String, dynamic>.from(e))).toList(),
    petName: j['petName'] as String? ?? '', breed: j['breed'] as String? ?? '',
    age: (j['age'] as num?)?.toInt() ?? 0, notes: j['notes'] as String? ?? '',
    fee: (j['fee'] as num?)?.toInt() ?? 0,
    days: (j['days'] as List? ?? const []).map((e) => (e as num).toInt()).toList(),
    time: j['time'] as String? ?? '07:00',
    eveningTime: j['eveningTime'] as String? ?? '',
    walkSession: j['walkSession'] as String? ??
        ((j['eveningTime'] as String? ?? '').trim().isNotEmpty ? 'both' : 'morning'),
    billingPlan: j['billingPlan'] as String? ?? 'monthly_both',
    sundaySession: j['sundaySession'] as String? ?? 'off',
    customTimes: (j['customTimes'] as List? ?? const []).map((e) => e.toString()).toList(),
    scheduleOverrides: (j['scheduleOverrides'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
    bookingId: j['bookingId'] as String? ?? '',
    createdAt: BusinessTime.tryParse(j['createdAt'] as String?),
    updatedAt: BusinessTime.tryParse(j['updatedAt'] as String?),
    durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 30,
    active: j['active'] as bool? ?? true,
  );
}

@immutable
class WalkRecord {
  const WalkRecord({
    required this.id, required this.customerId, required this.customerName,
    required this.petName, required this.scheduledAt, required this.startedAt,
    this.finishedAt, this.rescheduledFor, this.durationSeconds = 0, this.distanceMeters = 0,
    this.notes = '', this.route = const [], this.bookingId = '',
    this.customerUnavailable = false, this.unavailableReason = '',
    this.status = WalkStatusEngine.completedStatus,
    this.peeCount = 0, this.poopCount = 0,
    this.isMakeUp = false, this.makeUpFor,
  });

  final String id, customerId, customerName, petName, notes, bookingId, unavailableReason;
  final bool customerUnavailable;
  final bool isMakeUp;
  final DateTime? makeUpFor;
  final String status;
  final int peeCount, poopCount;
  final DateTime scheduledAt, startedAt;
  final DateTime? finishedAt, rescheduledFor;
  final int durationSeconds;
  final double distanceMeters;
  final List<Map<String, dynamic>> route;

  WalkRecord copyWith({DateTime? finishedAt, int? durationSeconds, double? distanceMeters, String? notes, List<Map<String, dynamic>>? route, String? status, DateTime? rescheduledFor, int? peeCount, int? poopCount, bool? isMakeUp, DateTime? makeUpFor, String? bookingId}) =>
    WalkRecord(id: id, customerId: customerId, customerName: customerName,
      petName: petName, scheduledAt: scheduledAt, startedAt: startedAt,
      bookingId: bookingId ?? this.bookingId, finishedAt: finishedAt ?? this.finishedAt, rescheduledFor: rescheduledFor ?? this.rescheduledFor,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      distanceMeters: distanceMeters ?? this.distanceMeters, notes: notes ?? this.notes, route: route ?? this.route,
      customerUnavailable: customerUnavailable, unavailableReason: unavailableReason,
      isMakeUp: isMakeUp ?? this.isMakeUp, makeUpFor: makeUpFor ?? this.makeUpFor,
      status: status ?? this.status,
      peeCount: peeCount ?? this.peeCount, poopCount: poopCount ?? this.poopCount);

  Map<String, dynamic> toJson() => {
    'id': id, 'customerId': customerId, 'customerName': customerName,
    'petName': petName, 'scheduledAt': BusinessTime.serializeWall(scheduledAt),
    'startedAt': BusinessTime.serialize(startedAt),
    'finishedAt': finishedAt == null ? null : BusinessTime.serialize(finishedAt!), 'rescheduledFor': rescheduledFor == null ? null : BusinessTime.serializeWall(rescheduledFor!),
    'durationSeconds': durationSeconds, 'distanceMeters': distanceMeters, 'notes': notes, 'route': route, 'bookingId': bookingId,
    'customerUnavailable': customerUnavailable, 'unavailableReason': unavailableReason,
    'status': status, 'isMakeUp': isMakeUp,
    'makeUpFor': makeUpFor == null ? null : BusinessTime.serializeWall(makeUpFor!),
    'peeCount': peeCount, 'poopCount': poopCount,
  };

  factory WalkRecord.fromJson(Map<String, dynamic> j) => WalkRecord(
    id: j['id'] as String, customerId: j['customerId'] as String,
    customerName: j['customerName'] as String? ?? '',
    petName: j['petName'] as String? ?? '',
    scheduledAt: BusinessTime.parse(j['scheduledAt'] as String),
    startedAt: BusinessTime.parse(j['startedAt'] as String),
    finishedAt: j['finishedAt'] == null ? null : BusinessTime.parse(j['finishedAt'] as String),
    rescheduledFor: j['rescheduledFor'] == null ? null : BusinessTime.parse(j['rescheduledFor'] as String),
    durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 0,
    distanceMeters: (j['distanceMeters'] as num?)?.toDouble() ?? 0,
    notes: j['notes'] as String? ?? '', bookingId: j['bookingId'] as String? ?? '',
    customerUnavailable: j['customerUnavailable'] as bool? ?? false,
    unavailableReason: j['unavailableReason'] as String? ?? '',
    status: j['status'] as String? ?? ((j['customerUnavailable'] as bool? ?? false) ? WalkStatusEngine.unavailableStatus : WalkStatusEngine.completedStatus),
    isMakeUp: j['isMakeUp'] as bool? ?? false,
    makeUpFor: BusinessTime.tryParse(j['makeUpFor'] as String?),
    peeCount: (j['peeCount'] as num?)?.toInt() ?? 0,
    poopCount: (j['poopCount'] as num?)?.toInt() ?? 0,
    route: (j['route'] as List? ?? const []).map((e) => Map<String, dynamic>.from((e as Map).map((k, v) => MapEntry(k as String, v is num ? v.toDouble() : v)))).toList(),
  );
}

@immutable
class WalkBooking {
  const WalkBooking({
    required this.id, required this.customerId, required this.billingPlan,
    required this.startDate, required this.fee, required this.days,
    required this.time, this.eveningTime = '', this.walkSession = 'morning',
    this.sundaySession = 'off', this.durationMinutes = 30, this.customTimes = const [], this.scheduleOverrides = const [], this.scheduleEffectiveFrom, this.previousSchedule, this.scheduleHistory = const [], this.closedAt, this.closeReason = '', this.endDate, this.nextPaymentDate, this.petId = '', this.petName = '', this.parentBookingId = '', this.sourceWalkId = '', this.createdAt, this.updatedAt, this.makeUpWalks = const [],
  });

  final String id, customerId, billingPlan, time, eveningTime, walkSession, sundaySession, parentBookingId, sourceWalkId;
  final DateTime startDate;
  final DateTime? closedAt, endDate, nextPaymentDate, createdAt, updatedAt, scheduleEffectiveFrom;
  final Map<String, dynamic>? previousSchedule;
  final List<Map<String, dynamic>> scheduleHistory;
  final String closeReason, petId, petName;
  final int fee, durationMinutes;
  final List<int> days;
  final List<String> customTimes;
  final List<Map<String, dynamic>> scheduleOverrides;
  final List<Map<String, dynamic>> makeUpWalks;

  WalkBooking copyWith({
    DateTime? startDate, DateTime? closedAt, String? closeReason,
    DateTime? endDate, DateTime? nextPaymentDate, DateTime? createdAt,
    DateTime? updatedAt, DateTime? scheduleEffectiveFrom, Map<String, dynamic>? previousSchedule, List<Map<String, dynamic>>? scheduleHistory, int? fee, List<int>? days,
    String? eveningTime, String? walkSession, String? sundaySession,
    int? durationMinutes, List<String>? customTimes, List<Map<String, dynamic>>? scheduleOverrides, String? petId,
    String? petName, String? parentBookingId, String? sourceWalkId, List<Map<String, dynamic>>? makeUpWalks,
  }) => WalkBooking(
    id: id, customerId: customerId, billingPlan: billingPlan,
    startDate: startDate ?? this.startDate, fee: fee ?? this.fee,
    days: days ?? this.days, time: time ?? this.time,
    eveningTime: eveningTime ?? this.eveningTime,
    walkSession: walkSession ?? this.walkSession,
    sundaySession: sundaySession ?? this.sundaySession,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    customTimes: customTimes ?? this.customTimes,
    scheduleOverrides: scheduleOverrides ?? this.scheduleOverrides,
    previousSchedule: previousSchedule ?? this.previousSchedule,
    scheduleHistory: scheduleHistory ?? this.scheduleHistory,
    scheduleEffectiveFrom: scheduleEffectiveFrom ?? this.scheduleEffectiveFrom,
    closedAt: closedAt ?? this.closedAt,
    closeReason: closeReason ?? this.closeReason,
    endDate: endDate ?? this.endDate,
    nextPaymentDate: nextPaymentDate ?? this.nextPaymentDate,
    petId: petId ?? this.petId, petName: petName ?? this.petName,
    parentBookingId: parentBookingId ?? this.parentBookingId,
    sourceWalkId: sourceWalkId ?? this.sourceWalkId,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    makeUpWalks: makeUpWalks ?? this.makeUpWalks,
  );

  bool get isOpen => closedAt == null;
  bool get isCancelled => closedAt != null;
  List<String> scheduleTimesFor(DateTime day) => ScheduleEngine.applyDateOverrides(
    times: ScheduleEngine.scheduleTimesFor(
      day: day,
      customTimes: customTimes,
      sundaySession: sundaySession,
      walkSession: walkSession,
      time: time,
      eveningTime: eveningTime,
    ),
    day: day,
    overrides: scheduleOverrides,
  );

  WalkBooking close(DateTime at, String reason) => WalkBooking(
    id: id, customerId: customerId, billingPlan: billingPlan,
    startDate: startDate, fee: fee, days: days, time: time,
    eveningTime: eveningTime, walkSession: walkSession,
    sundaySession: sundaySession, durationMinutes: durationMinutes, customTimes: customTimes,
    scheduleOverrides: scheduleOverrides, scheduleEffectiveFrom: scheduleEffectiveFrom,
    previousSchedule: previousSchedule, scheduleHistory: scheduleHistory,
    petId: petId, petName: petName, parentBookingId: parentBookingId, sourceWalkId: sourceWalkId,
    closedAt: at, closeReason: reason.trim(), endDate: endDate,
    nextPaymentDate: nextPaymentDate,
    createdAt: createdAt, updatedAt: at, makeUpWalks: makeUpWalks,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'customerId': customerId, 'billingPlan': billingPlan,
    'startDate': BusinessTime.serializeWall(startDate), 'endDate': endDate == null ? null : BusinessTime.serializeWall(endDate!), 'closedAt': closedAt == null ? null : BusinessTime.serialize(closedAt!), 'closeReason': closeReason,
    'fee': fee, 'days': days, 'time': time, 'eveningTime': eveningTime,
    'walkSession': walkSession, 'sundaySession': sundaySession,
    'customTimes': customTimes, 'scheduleOverrides': scheduleOverrides,
    'scheduleEffectiveFrom': scheduleEffectiveFrom == null ? null : BusinessTime.serializeWall(scheduleEffectiveFrom!),
    'previousSchedule': previousSchedule,
    'scheduleHistory': scheduleHistory,
    'makeUpWalks': makeUpWalks,
    'durationMinutes': durationMinutes,
    'petId': petId, 'petName': petName, 'parentBookingId': parentBookingId, 'sourceWalkId': sourceWalkId,
    'nextPaymentDate': nextPaymentDate == null ? null : BusinessTime.serializeWall(nextPaymentDate!),
    'createdAt': createdAt == null ? null : BusinessTime.serialize(createdAt!),
    'updatedAt': updatedAt == null ? null : BusinessTime.serialize(updatedAt!),
  };

  factory WalkBooking.fromJson(Map<String, dynamic> j) => WalkBooking(
    id: j['id'] as String, customerId: j['customerId'] as String,
    billingPlan: j['billingPlan'] as String? ?? 'monthly_both',
    startDate: BusinessTime.tryParse(j['startDate'] as String?) ?? BusinessTime.now(),
    endDate: BusinessTime.tryParse(j['endDate'] as String?),
    closedAt: BusinessTime.tryParse(j['closedAt'] as String?),
    fee: (j['fee'] as num?)?.toInt() ?? 0,
    days: (j['days'] as List? ?? const []).map((e) => (e as num).toInt()).toList(),
    time: j['time'] as String? ?? '07:00',
    eveningTime: j['eveningTime'] as String? ?? '',
    walkSession: j['walkSession'] as String? ?? 'morning',
    sundaySession: j['sundaySession'] as String? ?? 'off',
    customTimes: (j['customTimes'] as List? ?? const []).map((e) => e.toString()).toList(),
    scheduleOverrides: (j['scheduleOverrides'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
    scheduleEffectiveFrom: BusinessTime.tryParse(j['scheduleEffectiveFrom'] as String?),
    previousSchedule: j['previousSchedule'] is Map ? Map<String, dynamic>.from(j['previousSchedule'] as Map) : null,
    scheduleHistory: (j['scheduleHistory'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
    makeUpWalks: (j['makeUpWalks'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
    durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 30,
    petId: j['petId'] as String? ?? '', petName: j['petName'] as String? ?? '',
    parentBookingId: j['parentBookingId'] as String? ?? '', sourceWalkId: j['sourceWalkId'] as String? ?? '',
    closeReason: j['closeReason'] as String? ?? '',
    nextPaymentDate: BusinessTime.tryParse(j['nextPaymentDate'] as String?),
    createdAt: BusinessTime.tryParse(j['createdAt'] as String?),
    updatedAt: BusinessTime.tryParse(j['updatedAt'] as String?),
  );
}

DateTime? _scheduledTime(DateTime day, String value) {
  final parts = value.trim().split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return BusinessTime.at(day.year, day.month, day.day, hour, minute);
}

class AppData extends ChangeNotifier {
  // Share storage-change notifications across AppData instances (for example,
  // the Finance screen keeps its own instance while HomeShell owns another).
  static final ValueNotifier<int> _storageRevision = ValueNotifier<int>(0);
  late int _observedRevision;

  AppData() {
    _observedRevision = _storageRevision.value;
    _storageRevision.addListener(_handleExternalSave);
    _missedWalkTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      markOverdueMorningWalksMissed().catchError((Object error) {
        debugPrint('Automatic missed-walk status update failed: $error');
      });
    });
  }

  Timer? _missedWalkTimer;
  DateTime? _lastMissedHistoryBackfillDay;

  void _handleExternalSave() {
    if (_storageRevision.value == _observedRevision) return;
    _observedRevision = _storageRevision.value;
    load();
  }

  @override
  void dispose() {
    _missedWalkTimer?.cancel();
    _storageRevision.removeListener(_handleExternalSave);
    super.dispose();
  }

  List<WalkCustomer> customers = [];

  String _nextWalkId({Iterable<String> additional = const []}) => nextNumericId(NumericIdCategory.walk, [
    ...walks.map((walk) => walk.id),
    if (activeWalk != null) activeWalk!.id,
    if (_pendingStartWalk != null) _pendingStartWalk!.id,
    if (_pendingFinishWalk != null) _pendingFinishWalk!.id,
    ...additional,
  ]);
  List<WalkRecord> walks = [];
  List<WalkBooking> bookings = [];
  WalkRecord? activeWalk;
  // Retain stable IDs after ambiguous network failures so retries upsert the same Cloud records.
  WalkRecord? _pendingStartWalk;
  WalkRecord? _pendingFinishWalk;
  bool _needsCloudReconciliation = false;
  Future<void> _activeNotesWrite = Future<void>.value();
  Future<void> _cloudWriteTail = Future<void>.value();

  /// Serialize Cloud writes so concurrent edits cannot race route offsets or
  /// overwrite the ordering of related business-record saves.
  Future<T> _serializeCloudWrite<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    final previous = _cloudWriteTail;
    final next = Completer<void>();
    _cloudWriteTail = next.future;
    () async {
      await previous;
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      } finally {
        next.complete();
      }
    }();
    return completer.future;
  }
  final Map<String, String> _cloudCustomerFingerprints = {};
  final Map<String, String> _cloudBookingFingerprints = {};
  final Map<String, String> _cloudWalkFingerprints = {};
  final Map<String, int> _cloudRouteLengths = {};

  /// Load business records only from the authenticated Cloud account.
  Future<void> load() async {
    final cloud = await CloudDataGateway.instance.downloadAll();
    await replaceWithCloudData(cloud);
    await markOverdueMorningWalksMissed();
  }

  Future<void> _reconcileIfNeeded() async {
    if (!_needsCloudReconciliation) return;
    // Resolve a write whose response may have been lost before accepting
    // another mutation. The Cloud snapshot is the source of truth.
    final cloud = await CloudDataGateway.instance.downloadAll();
    await replaceWithCloudData(cloud);
  }

  void _rememberCloudState() {
    _cloudCustomerFingerprints
      ..clear()
      ..addEntries(customers.map((item) => MapEntry(item.id, jsonEncode(item.toJson()))));
    _cloudBookingFingerprints
      ..clear()
      ..addEntries(bookings.map((item) => MapEntry(item.id, jsonEncode(item.toJson()))));
    _cloudWalkFingerprints.clear();
    _cloudRouteLengths.clear();
    final allWalks = [...walks, if (activeWalk != null) activeWalk!];
    for (final item in allWalks) {
      final record = item.toJson();
      final route = (record['route'] as List? ?? const []);
      record.remove('route');
      _cloudWalkFingerprints[item.id] = jsonEncode(record);
      _cloudRouteLengths[item.id] = route.length;
    }
  }

  Future<void> _save() => _serializeCloudWrite(_saveUnlocked);

  Future<void> _saveUnlocked() async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। डेटा सेव नहीं किया गया।');
    }
    final customerRecords = customers.map((e) => e.toJson())
      .where((record) => _cloudCustomerFingerprints[record['id']] != jsonEncode(record)).toList();
    final bookingRecords = bookings.map((e) => e.toJson())
      .where((record) => _cloudBookingFingerprints[record['id']] != jsonEncode(record)).toList();
    final allWalks = [...walks, if (activeWalk != null) activeWalk!];
    final walkRecords = <Map<String, dynamic>>[];
    for (final item in allWalks) {
      final record = item.toJson();
      final route = List<dynamic>.from(record['route'] as List? ?? const []);
      record.remove('route');
      final forceRouteReplacement = !_cloudWalkFingerprints.containsKey(item.id);
      final metadataChanged = _cloudWalkFingerprints[item.id] != jsonEncode(record);
      final previousLength = _cloudRouteLengths[item.id] ?? 0;
      final routeChanged = route.length != previousLength;
      if (!metadataChanged && !routeChanged) continue;
      final offset = route.length < previousLength ? 0 : previousLength;
      final routeDelta = route.skip(offset).toList();
      if (routeDelta.isNotEmpty) {
        for (var chunkOffset = 0; chunkOffset < routeDelta.length; chunkOffset += 1000) {
          walkRecords.add({
            ...record,
            'route': routeDelta.skip(chunkOffset).take(1000).toList(),
            'routeOffset': offset + chunkOffset,
          });
        }
      } else if (route.length < previousLength || forceRouteReplacement) {
        // An empty route still needs an explicit offset-zero replacement.
        record['route'] = <dynamic>[];
        record['routeOffset'] = 0;
        walkRecords.add(record);
      } else {
        walkRecords.add(record);
      }
    }
    final batches = <Map<String, dynamic>>[];
    for (var i = 0; i < customerRecords.length; i += 10) {
      batches.add({'customers': customerRecords.skip(i).take(10).toList()});
    }
    for (var i = 0; i < bookingRecords.length; i += 10) {
      batches.add({'bookings': bookingRecords.skip(i).take(10).toList()});
    }
    for (final walk in walkRecords) {
      batches.add({'walks': [walk]});
    }
    if (batches.isEmpty) return;
    for (var i = 0; i < batches.length; i++) {
      final batch = batches[i];
      Map<String, dynamic> response;
      try {
        response = await CloudDataGateway.instance.syncBatch({
          ...batch,
          'complete': i == batches.length - 1,
        });
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
      final accepted = response['accepted'];
      if (accepted is! Map) {
        _needsCloudReconciliation = true;
        throw Exception('Cloud ने डेटा सेव होने की पुष्टि नहीं की।');
      }
      for (final type in const ['customers', 'bookings', 'walks']) {
        final submitted = (batch[type] as List?)?.length ?? 0;
        if (submitted > 0 && (accepted[type] is! num || (accepted[type] as num).toInt() != submitted)) {
          _needsCloudReconciliation = true;
          throw Exception('Cloud में $type डेटा पूरा सेव नहीं हुआ।');
        }
      }
    }
    for (final record in customerRecords) {
      _cloudCustomerFingerprints[record['id'] as String] = jsonEncode(record);
    }
    for (final record in bookingRecords) {
      _cloudBookingFingerprints[record['id'] as String] = jsonEncode(record);
    }
    for (final item in allWalks) {
      final record = item.toJson();
      final route = (record['route'] as List? ?? const []);
      record.remove('route');
      _cloudWalkFingerprints[item.id] = jsonEncode(record);
      _cloudRouteLengths[item.id] = route.length;
    }
    notifyListeners();
  }

  Map<String, dynamic> exportBackup() => {
    'customers': customers.map((e) => e.toJson()).toList(),
    'walks': walks.map((e) => e.toJson()).toList(),
    'bookings': bookings.map((e) => e.toJson()).toList(),
    'activeWalk': activeWalk?.toJson(),
  };

  /// Replace all in-memory business data with the authoritative Cloud snapshot.
  /// Unlike mergeCloudData, this deliberately does not read or write local business storage.
  Future<void> replaceWithCloudData(Map<String, dynamic> cloud) async {
    List<dynamic> records(String key) {
      final value = cloud[key];
      if (value is! List) throw FormatException('Cloud $key data is invalid');
      return value;
    }
    final deletedIds = <String, Set<String>>{};
    for (final raw in records('deletions')) {
      if (raw is! Map) throw const FormatException('Invalid cloud deletion record');
      final item = Map<String, dynamic>.from(raw);
      final type = item['entityType']?.toString() ?? '';
      final id = item['id']?.toString() ?? '';
      if (!const {'customer', 'booking', 'walk', 'payment', 'expense'}.contains(type) || id.isEmpty) {
        throw const FormatException('Invalid cloud deletion marker');
      }
      (deletedIds[type] ??= <String>{}).add(id);
    }
    List<T> decode<T>(String key, T Function(Map<String, dynamic>) fromJson, String label) {
      return records(key).map((raw) {
        if (raw is! Map) throw FormatException('Invalid cloud $label record');
        return fromJson(Map<String, dynamic>.from(raw));
      }).toList();
    }
    final nextCustomers = decode('customers', WalkCustomer.fromJson, 'customer')
        .where((item) => deletedIds['customer']?.contains(item.id) != true).toList();
    final nextBookings = decode('bookings', WalkBooking.fromJson, 'booking')
        .where((item) => deletedIds['booking']?.contains(item.id) != true).toList();
    final incomingWalks = decode('walks', WalkRecord.fromJson, 'walk');
    final nextWalks = incomingWalks.where((walk) => walk.finishedAt != null &&
        deletedIds['walk']?.contains(walk.id) != true).toList();
    final activeCandidates = incomingWalks.where((walk) => walk.finishedAt == null &&
        deletedIds['walk']?.contains(walk.id) != true).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    var migratedActive = activeCandidates.isEmpty ? null : activeCandidates.first;
    final migratedBookingIds = <String>[];
    for (final legacy in nextBookings.where((item) => item.billingPlan == 'makeup').toList()) {
      final parentIndex = nextBookings.indexWhere((item) =>
        item.id == legacy.parentBookingId && item.customerId == legacy.customerId);
      if (parentIndex < 0 || legacy.parentBookingId.isEmpty) continue;
      final sourceRecords = nextWalks.where((walk) => walk.id == legacy.sourceWalkId).toList();
      final targetAt = _scheduledTime(legacy.startDate, legacy.time);
      final matchingSourceWalks = targetAt == null ? <WalkRecord>[] : nextWalks.where((walk) =>
        walk.customerId == legacy.customerId &&
        walk.bookingId == legacy.parentBookingId &&
        walk.status == WalkStatusEngine.rescheduledStatus &&
        walk.rescheduledFor != null &&
        WalkStatusEngine.sameScheduledSlot(walk.rescheduledFor!, targetAt)
      ).toList();
      final sourceWalk = sourceRecords.isNotEmpty
        ? sourceRecords.first
        : matchingSourceWalks.isEmpty ? null : matchingSourceWalks.first;
      final sourceAt = sourceWalk?.scheduledAt;
      if (sourceAt == null || targetAt == null) continue;
      final parent = nextBookings[parentIndex];
      if (!parent.makeUpWalks.any((item) => item['sourceWalkId'] == legacy.sourceWalkId)) {
        nextBookings[parentIndex] = parent.copyWith(makeUpWalks: [
          ...parent.makeUpWalks,
          {
            'scheduledAt': BusinessTime.serializeWall(targetAt),
            'sourceAt': BusinessTime.serializeWall(sourceAt),
            'sourceWalkId': legacy.sourceWalkId,
          },
        ]);
      }
      nextWalks = nextWalks.map((walk) => walk.bookingId == legacy.id
        ? walk.copyWith(bookingId: legacy.parentBookingId, isMakeUp: true, makeUpFor: sourceAt) : walk).toList();
      if (migratedActive?.bookingId == legacy.id) {
        migratedActive = migratedActive!.copyWith(bookingId: legacy.parentBookingId, isMakeUp: true, makeUpFor: sourceAt);
      }
      migratedBookingIds.add(legacy.id);
    }
    nextBookings.removeWhere((item) => migratedBookingIds.contains(item.id));
    // A complete Cloud snapshot resolves any write whose response was lost.
    _pendingStartWalk = null;
    _pendingFinishWalk = null;
    _needsCloudReconciliation = false;
    customers = nextCustomers;
    bookings = nextBookings;
    walks = nextWalks;
    activeWalk = migratedActive;
    if (migratedBookingIds.isNotEmpty) {
      await _saveUnlocked();
      await CloudDataGateway.instance.deleteCloudRecords(
        migratedBookingIds.map((id) => {'entityType': 'booking', 'id': id}).toList(),
      );
    }
    _rememberCloudState();
    notifyListeners();
    await WalkNotificationService.instance.sync(this);
  }

  Future<void> mergeCloudData(Map<String, dynamic> cloud) async {
    List<T> mergeById<T>(List<T> local, List<dynamic> incoming, T Function(Map<String, dynamic>) decode, String label) {
      final result = [...local];
      final known = local.map((item) => (item as dynamic).id as String).toSet();
      for (final raw in incoming) {
        if (raw is! Map) throw FormatException('Invalid cloud $label record');
        final item = decode(Map<String, dynamic>.from(raw));
        final id = (item as dynamic).id as String;
        if (known.add(id)) result.add(item);
      }
      return result;
    }
    final deletedIds = <String, Set<String>>{};
    final rawDeletions = cloud['deletions'] as List? ?? const [];
    for (final raw in rawDeletions) {
      if (raw is! Map) throw const FormatException('Invalid cloud deletion record');
      final item = Map<String, dynamic>.from(raw);
      final type = item['entityType']?.toString() ?? '';
      final id = item['id']?.toString() ?? '';
      if (!const {'customer', 'booking', 'walk', 'payment', 'expense'}.contains(type) || id.isEmpty) {
        throw const FormatException('Invalid cloud deletion marker');
      }
      (deletedIds[type] ??= <String>{}).add(id);
    }
    final nextCustomers = mergeById(customers, cloud['customers'] as List, WalkCustomer.fromJson, 'customer')
        .where((item) => deletedIds['customer']?.contains(item.id) != true).toList();
    final nextBookings = mergeById(bookings, cloud['bookings'] as List, WalkBooking.fromJson, 'booking')
        .where((item) => deletedIds['booking']?.contains(item.id) != true).toList();
    final incomingWalks = (cloud['walks'] as List)
        .map((raw) {
          if (raw is! Map) throw const FormatException('Invalid cloud walk record');
          return WalkRecord.fromJson(Map<String, dynamic>.from(raw));
        }).toList();
    final completedWalks = incomingWalks.where((walk) => walk.finishedAt != null).toList();
    final unfinishedWalks = incomingWalks.where((walk) => walk.finishedAt == null).toList();
    final nextWalks = mergeById(walks, completedWalks.map((walk) => walk.toJson()).toList(), WalkRecord.fromJson, 'walk')
        .where((item) => deletedIds['walk']?.contains(item.id) != true).toList();
    var nextActiveWalk = activeWalk != null && deletedIds['walk']?.contains(activeWalk!.id) == true ? null : activeWalk;
    if (nextActiveWalk == null && unfinishedWalks.isNotEmpty) {
      unfinishedWalks.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      nextActiveWalk = unfinishedWalks.first;
    }
    customers = nextCustomers;
    bookings = nextBookings;
    walks = nextWalks;
    activeWalk = nextActiveWalk;
    await _save();
    await WalkNotificationService.instance.sync(this);
  }

  Future<void> restoreBackup(Map<String, dynamic> backup, {bool syncCloud = true}) async {
    final nextCustomers = (backup['customers'] as List)
        .map((e) => WalkCustomer.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final nextWalks = (backup['walks'] as List)
        .map((e) => WalkRecord.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final nextBookings = (backup['bookings'] as List? ?? const [])
        .map((e) => WalkBooking.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final active = backup['activeWalk'];
    final nextActive = active == null
        ? null
        : WalkRecord.fromJson(Map<String, dynamic>.from(active as Map));

    if (!syncCloud) {
      customers = nextCustomers;
      walks = nextWalks;
      bookings = nextBookings;
      activeWalk = nextActive;
      _pendingStartWalk = null;
      _pendingFinishWalk = null;
      _needsCloudReconciliation = false;
      _rememberCloudState();
      notifyListeners();
      await WalkNotificationService.instance.sync(this);
      return;
    }

    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final keepCustomers = nextCustomers.map((item) => item.id).toSet();
      final keepBookings = nextBookings.map((item) => item.id).toSet();
      final keepWalks = {
        ...nextWalks.map((item) => item.id),
        if (nextActive != null) nextActive.id,
      };
      final deletions = <Map<String, dynamic>>[
        for (final item in customers)
          if (!keepCustomers.contains(item.id))
            {'entityType': 'customer', 'id': item.id},
        for (final item in bookings)
          if (!keepBookings.contains(item.id))
            {'entityType': 'booking', 'id': item.id},
        for (final item in [...walks, if (activeWalk != null) activeWalk!])
          if (!keepWalks.contains(item.id))
            {'entityType': 'walk', 'id': item.id},
      ];
      try {
        await CloudDataGateway.instance.deleteCloudRecords(deletions);
        customers = nextCustomers;
        walks = nextWalks;
        bookings = nextBookings;
        activeWalk = nextActive;
        _pendingStartWalk = null;
        _pendingFinishWalk = null;
        _cloudCustomerFingerprints.clear();
        _cloudBookingFingerprints.clear();
        _cloudWalkFingerprints.clear();
        _cloudRouteLengths.clear();
        await _saveUnlocked();
        await WalkNotificationService.instance.sync(this);
        notifyListeners();
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
    });
  }

  Map<String, dynamic> _withFinanceAudit(Map<String, dynamic> payment) {
    final now = BusinessTime.now();
    final timestamp = BusinessTime.serialize(now);
    return {
      ...payment,
      'createdAt': payment['createdAt'] ?? timestamp,
      'updatedAt': timestamp,
    };
  }

  WalkCustomer _withCustomerAudit(WalkCustomer incoming) {
    WalkCustomer? existing;
    for (final item in customers) {
      if (item.id == incoming.id) { existing = item; break; }
    }
    final now = BusinessTime.now();
    return incoming.copyWith(
      createdAt: incoming.createdAt ?? (existing == null ? now : existing.createdAt),
      updatedAt: now,
    );
  }

  WalkBooking _withBookingAudit(WalkBooking incoming) {
    WalkBooking? existing;
    for (final item in bookings) {
      if (item.id == incoming.id) { existing = item; break; }
    }
    final now = BusinessTime.now();
    return incoming.copyWith(
      createdAt: incoming.createdAt ?? (existing == null ? now : existing.createdAt),
      updatedAt: now,
    );
  }

  /// Save a new/updated customer, optional initial booking and optional
  /// initial payment in one authenticated Cloud request. For these small
  /// related records the Worker submits the SQL statements in one D1 batch.
  Future<void> saveCustomerBundle(
    WalkCustomer customer, {
    WalkBooking? booking,
    Map<String, dynamic>? payment,
  }) async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। डेटा सेव नहीं किया गया।');
    }
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      CustomerBookingEngine.validateCustomer(
        name: customer.name,
        phone: customer.phone,
        flat: customer.addressFlat,
        society: customer.addressSociety,
        area: customer.addressArea,
        city: customer.addressCity,
        pin: customer.addressPin,
        petNames: customer.customerPets.map((pet) => pet.name),
      );
      if (booking != null) {
        if (booking.customerId != customer.id) {
          throw ArgumentError('Booking customer does not match the customer record.');
        }
        CustomerBookingEngine.validateBooking(
          customerId: booking.customerId, bookingId: booking.id,
          fee: booking.fee, days: booking.days, time: booking.time,
          eveningTime: booking.eveningTime, walkSession: booking.walkSession,
          durationMinutes: booking.durationMinutes, customTimes: booking.customTimes,
        );
      }
      final savedCustomer = _withCustomerAudit(customer);
      final savedBooking = booking == null ? null : _withBookingAudit(booking);
      final savedPayment = payment == null ? null : _withFinanceAudit(payment);
      Map<String, dynamic> response;
      try {
        response = await CloudDataGateway.instance.syncBatch({
          'customers': [savedCustomer.toJson()],
          if (savedBooking != null) 'bookings': [savedBooking.toJson()],
          if (savedPayment != null) 'payments': [savedPayment],
          'complete': true,
        });
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
      final accepted = response['accepted'];
      if (accepted is! Map ||
          accepted['customers'] != 1 ||
          (savedBooking != null && accepted['bookings'] != 1) ||
          (payment != null && accepted['payments'] != 1)) {
        _needsCloudReconciliation = true;
        throw Exception('Cloud ने Customer, Booking और Payment की पूरी पुष्टि नहीं की।');
      }
      final customerIndex = customers.indexWhere((item) => item.id == savedCustomer.id);
      customers = customerIndex < 0
          ? [...customers, savedCustomer]
          : [...customers]..[customerIndex] = savedCustomer;
      _cloudCustomerFingerprints[savedCustomer.id] = jsonEncode(savedCustomer.toJson());
      if (savedBooking != null) {
        final bookingIndex = bookings.indexWhere((item) => item.id == savedBooking.id);
        bookings = bookingIndex < 0
            ? [...bookings, savedBooking]
            : [...bookings]..[bookingIndex] = savedBooking;
        _cloudBookingFingerprints[savedBooking.id] = jsonEncode(savedBooking.toJson());
      }
      notifyListeners();
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Customer bundle saved; notification refresh failed: $error');
      }
    });
  }

  Future<void> saveCustomer(WalkCustomer customer) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final savedCustomer = _withCustomerAudit(customer);
      final previous = customers;
      final index = customers.indexWhere((item) => item.id == savedCustomer.id);
      customers = index < 0
          ? [...customers, savedCustomer]
          : [...customers]..[index] = savedCustomer;
      try {
        await _saveUnlocked();
      } catch (_) {
        customers = previous;
        notifyListeners();
        rethrow;
      }
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Customer saved; notification refresh failed: $error');
      }
    });
  }

  /// Save a booking and its initial payment together in one Cloud batch.
  Future<void> saveBookingBundle(
    WalkBooking booking, {
    Map<String, dynamic>? payment,
  }) async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। डेटा सेव नहीं किया गया।');
    }
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      CustomerBookingEngine.validateBooking(
        customerId: booking.customerId, bookingId: booking.id,
        fee: booking.fee, days: booking.days, time: booking.time,
        eveningTime: booking.eveningTime, walkSession: booking.walkSession,
        durationMinutes: booking.durationMinutes, customTimes: booking.customTimes,
      );
      final savedBooking = _withBookingAudit(booking);
      final savedPayment = payment == null ? null : _withFinanceAudit(payment);
      WalkCustomer? owner;
      for (final candidate in customers) {
        if (candidate.id == savedBooking.customerId) { owner = candidate; break; }
      }
      final targetPetId = savedBooking.petId.isNotEmpty
          ? savedBooking.petId : owner?.customerPets.first.id ?? '';
      CustomerBookingEngine.ensureNoActiveBookingForPet(
        existing: bookings.map((item) => (
          bookingId: item.id,
          customerId: item.customerId,
          petId: item.petId.isNotEmpty ? item.petId : owner?.customerPets.first.id ?? '',
          isOpen: item.isOpen,
        )),
        customerId: savedBooking.customerId,
        petId: targetPetId,
        candidateBookingId: savedBooking.id,
      );
      final records = <WalkBooking>[];
      if (!bookings.any((item) => item.customerId == savedBooking.customerId)) {
        WalkCustomer? legacy;
        for (final candidate in customers) {
          if (candidate.id == savedBooking.customerId) { legacy = candidate; break; }
        }
        if (legacy != null) {
          records.add(WalkBooking(
            id: 'legacy-${legacy.id}',
            customerId: legacy.id,
            billingPlan: legacy.billingPlan,
            startDate: BusinessTime.at(2000),
            fee: legacy.fee,
            days: legacy.days,
            time: legacy.time,
            eveningTime: legacy.eveningTime,
            walkSession: legacy.walkSession,
            sundaySession: legacy.sundaySession,
            durationMinutes: legacy.durationMinutes,
            customTimes: legacy.customTimes,
            scheduleOverrides: legacy.scheduleOverrides,
            petId: legacy.customerPets.first.id,
            petName: legacy.customerPets.first.name,
          ));
        }
      }
      records.add(savedBooking);
      Map<String, dynamic> response;
      try {
        response = await CloudDataGateway.instance.syncBatch({
          'bookings': records.map((item) => item.toJson()).toList(),
          if (savedPayment != null) 'payments': [savedPayment],
          'complete': true,
        });
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
      final accepted = response['accepted'];
      if (accepted is! Map ||
          accepted['bookings'] != records.length ||
          (payment != null && accepted['payments'] != 1)) {
        _needsCloudReconciliation = true;
        throw Exception('Cloud ने Booking और Payment की पूरी पुष्टि नहीं की।');
      }
      for (final item in records) {
        final index = bookings.indexWhere((existing) => existing.id == item.id);
        bookings = index < 0
            ? [...bookings, item]
            : [...bookings]..[index] = item;
        _cloudBookingFingerprints[item.id] = jsonEncode(item.toJson());
      }
      notifyListeners();
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Booking bundle saved; notification refresh failed: $error');
      }
    });
  }

  Future<void> saveBooking(WalkBooking booking) async {
    CustomerBookingEngine.validateBooking(
      customerId: booking.customerId, bookingId: booking.id,
      fee: booking.fee, days: booking.days, time: booking.time,
      eveningTime: booking.eveningTime, walkSession: booking.walkSession,
      durationMinutes: booking.durationMinutes, customTimes: booking.customTimes,
    );
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final savedBooking = _withBookingAudit(booking);
      final previous = bookings;
      final existingForCustomer = bookings
          .where((item) => item.customerId == savedBooking.customerId).toList();
      if (existingForCustomer.isEmpty) {
        WalkCustomer? legacy;
        for (final candidate in customers) {
          if (candidate.id == savedBooking.customerId) { legacy = candidate; break; }
        }
        if (legacy != null) {
          bookings = [...bookings, WalkBooking(
            id: 'legacy-${legacy.id}', customerId: legacy.id,
            billingPlan: legacy.billingPlan, startDate: BusinessTime.at(2000),
            fee: legacy.fee, days: legacy.days, time: legacy.time,
            eveningTime: legacy.eveningTime, walkSession: legacy.walkSession,
            sundaySession: legacy.sundaySession, durationMinutes: legacy.durationMinutes,
            customTimes: legacy.customTimes, scheduleOverrides: legacy.scheduleOverrides,
            petId: legacy.customerPets.first.id, petName: legacy.customerPets.first.name,
          )];
        }
      }
      final index = bookings.indexWhere((item) => item.id == savedBooking.id);
      bookings = index < 0
          ? [...bookings, savedBooking]
          : [...bookings]..[index] = savedBooking;
      try {
        await _saveUnlocked();
      } catch (_) {
        bookings = previous;
        notifyListeners();
        rethrow;
      }
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Booking saved; notification refresh failed: $error');
      }
    });
  }

  Future<void> replaceBookingBundle(
    String oldBookingId,
    WalkBooking replacement, {
    Map<String, dynamic>? payment,
  }) async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। डेटा सेव नहीं किया गया।');
    }
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      CustomerBookingEngine.validateBooking(
        customerId: replacement.customerId, bookingId: replacement.id,
        fee: replacement.fee, days: replacement.days, time: replacement.time,
        eveningTime: replacement.eveningTime, walkSession: replacement.walkSession,
        durationMinutes: replacement.durationMinutes, customTimes: replacement.customTimes,
      );
      final savedReplacement = _withBookingAudit(replacement);
      final savedPayment = payment == null ? null : _withFinanceAudit(payment);
      final oldIndex = bookings.indexWhere((item) => item.id == oldBookingId);
      if (oldIndex < 0 || BookingLifecycleEngine.replacementIssue(
        sourceBookingIsOpen: oldIndex >= 0 && bookings[oldIndex].isOpen,
      ) != null) {
        throw StateError('Active booking not found.');
      }
      final sourceBooking = bookings[oldIndex];
      final identityIssue = BookingLifecycleEngine.replacementIdentityIssue(
        sourceBookingId: oldBookingId,
        replacementBookingId: savedReplacement.id,
        sameCustomer: sourceBooking.customerId == savedReplacement.customerId,
        replacementIdAlreadyExists: bookings.any((item) =>
          item.id == savedReplacement.id && item.id != oldBookingId),
      );
      if (identityIssue != null) {
        throw StateError('Replacement booking identity is invalid: $identityIssue');
      }
      final upgradeIssue = BookingLifecycleEngine.upgradePlanIssue(
        currentPlan: bookings[oldIndex].billingPlan,
        selectedPlan: replacement.billingPlan,
      );
      if (upgradeIssue != null) {
        throw StateError('A different supported booking plan is required for upgrade.');
      }
      final closedOld = bookings[oldIndex].close(BusinessTime.now(), 'Upgraded booking');
      final next = [...bookings]..[oldIndex] = closedOld;
      final replacementIndex = next.indexWhere((item) => item.id == savedReplacement.id);
      if (replacementIndex < 0) {
        next.add(savedReplacement);
      } else {
        next[replacementIndex] = savedReplacement;
      }
      try {
        final response = await CloudDataGateway.instance.syncBatch({
          'bookings': [closedOld.toJson(), savedReplacement.toJson()],
          if (savedPayment != null) 'payments': [savedPayment],
          'complete': true,
        });
        final accepted = response['accepted'];
        if (accepted is! Map || accepted['bookings'] != 2 ||
            (savedPayment != null && accepted['payments'] != 1)) {
          throw Exception('Cloud ने Upgrade की पूरी पुष्टि नहीं की।');
        }
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
      bookings = next;
      _cloudBookingFingerprints[closedOld.id] = jsonEncode(closedOld.toJson());
      _cloudBookingFingerprints[replacement.id] = jsonEncode(savedReplacement.toJson());
      notifyListeners();
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Booking upgraded; notification refresh failed: $error');
      }
    });
  }

  Future<void> cancelBooking(String bookingId, {required String reason}) async {
    final normalizedReason = BookingLifecycleEngine.validateCancellationReason(reason);
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final index = bookings.indexWhere((item) => item.id == bookingId);
      if (index < 0 || !BookingLifecycleEngine.canCancel(isOpen: bookings[index].isOpen)) return;
      final previous = bookings;
      bookings = [...bookings]..[index] = bookings[index].close(BusinessTime.now(), normalizedReason);
      try {
        await _saveUnlocked();
      } catch (_) {
        bookings = previous;
        notifyListeners();
        rethrow;
      }
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Booking cancelled; notification refresh failed: $error');
      }
    });
  }

  // Backward-compatible alias for older callers; new UI uses cancellation terminology.
  Future<void> closeBooking(String bookingId, {String reason = ''}) =>
      cancelBooking(bookingId, reason: reason);

  Future<void> setCustomerActive(String id, bool active) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final index = customers.indexWhere((item) => item.id == id);
      if (index < 0) return;
      final previous = customers;
      customers = [...customers]..[index] = customers[index].copyWith(active: active, updatedAt: BusinessTime.now());
      try {
        await _saveUnlocked();
      } catch (_) {
        customers = previous;
        notifyListeners();
        rethrow;
      }
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Customer status saved; notification refresh failed: $error');
      }
    });
  }

  List<({WalkCustomer customer, DateTime startDate, DateTime? endDate})> _scheduledCustomers() {
    final result = <({WalkCustomer customer, DateTime startDate, DateTime? endDate})>[];
    for (final base in customers.where((e) => e.active)) {
      final customerBookings = bookings.where((b) => b.customerId == base.id).toList();
      if (customerBookings.isEmpty) {
        result.add((customer: base, startDate: BusinessTime.at(2000), endDate: null));
        continue;
      }
      for (final booking in customerBookings.where((b) => b.isOpen)) {
        final pet = base.customerPets.firstWhere(
          (item) => item.id == booking.petId,
          orElse: () => base.customerPets.first,
        );
        WalkCustomer scheduleCustomer(Map<String, dynamic>? schedule) {
          List<int> scheduleDays() => (schedule?['days'] as List? ?? booking.days)
              .map((value) => (value as num).toInt()).toList();
          List<String> scheduleStrings(String key, List<String> fallback) =>
              (schedule?[key] as List? ?? fallback).map((value) => value.toString()).toList();
          return WalkCustomer(
            id: base.id, name: base.name, phone: base.phone, address: base.address,
            addressFlat: base.addressFlat, addressSociety: base.addressSociety,
            addressArea: base.addressArea, addressCity: base.addressCity, addressPin: base.addressPin,
            pets: [pet],
            petName: booking.petName.isNotEmpty ? booking.petName : pet.name,
            breed: pet.breed, age: pet.age, notes: pet.notes,
            fee: booking.fee, days: scheduleDays(),
            time: schedule?['time'] as String? ?? booking.time,
            eveningTime: schedule?['eveningTime'] as String? ?? booking.eveningTime,
            walkSession: schedule?['walkSession'] as String? ?? booking.walkSession,
            billingPlan: booking.billingPlan,
            sundaySession: schedule?['sundaySession'] as String? ?? booking.sundaySession,
            customTimes: scheduleStrings('customTimes', booking.customTimes),
            scheduleOverrides: (schedule?['scheduleOverrides'] as List? ?? booking.scheduleOverrides)
                .whereType<Map>().map((value) => Map<String, dynamic>.from(value)).toList(),
            bookingId: booking.id, durationMinutes: booking.durationMinutes, active: true,
          );
        }

        final revisions = <Map<String, dynamic>>[
          ...booking.scheduleHistory,
        ];
        if (revisions.isEmpty && booking.scheduleEffectiveFrom != null &&
            booking.previousSchedule != null) {
          revisions.add({
            'effectiveFrom': BusinessTime.serializeWall(booking.scheduleEffectiveFrom!),
            'schedule': booking.previousSchedule,
          });
        }
        revisions.sort((first, second) {
          final firstAt = BusinessTime.tryParse(first['effectiveFrom'] as String?);
          final secondAt = BusinessTime.tryParse(second['effectiveFrom'] as String?);
          if (firstAt == null) return secondAt == null ? 0 : -1;
          if (secondAt == null) return 1;
          return firstAt.compareTo(secondAt);
        });
        var segmentStart = BusinessTime.at(
          booking.startDate.year, booking.startDate.month, booking.startDate.day,
        );
        for (final revision in revisions) {
          final effectiveAt = BusinessTime.tryParse(revision['effectiveFrom'] as String?);
          final snapshot = revision['schedule'];
          if (effectiveAt == null || snapshot is! Map) continue;
          final boundary = BusinessTime.at(
            effectiveAt.year, effectiveAt.month, effectiveAt.day,
          );
          final previousEnd = boundary.subtract(const Duration(days: 1));
          if (!previousEnd.isBefore(segmentStart)) {
            final boundedEnd = booking.endDate == null || previousEnd.isBefore(booking.endDate!)
                ? previousEnd : booking.endDate;
            result.add((
              customer: scheduleCustomer(Map<String, dynamic>.from(snapshot)),
              startDate: segmentStart,
              endDate: boundedEnd,
            ));
          }
          segmentStart = boundary.isAfter(segmentStart) ? boundary : segmentStart;
        }
        final effectiveEnd = booking.endDate;
        if (effectiveEnd == null || !effectiveEnd.isBefore(segmentStart)) {
          result.add((
            customer: scheduleCustomer(null),
            startDate: segmentStart,
            endDate: effectiveEnd,
          ));
        }
      }
    }
    return result;
  }

  List<({WalkCustomer customer, DateTime at})> notificationCandidates({int daysAhead = 7}) {
    final now = BusinessTime.now();
    final result = <({WalkCustomer customer, DateTime at})>[];
    for (final entry in _scheduledCustomers()) {
      final customer = entry.customer;
      for (var offset = -1; offset < daysAhead; offset++) {
        final day = BusinessTime.at(now.year, now.month, now.day).add(Duration(days: offset));
        if (day.isBefore(BusinessTime.at(entry.startDate.year, entry.startDate.month, entry.startDate.day))) continue;
        if (entry.endDate != null && day.isAfter(BusinessTime.at(entry.endDate!.year, entry.endDate!.month, entry.endDate!.day))) continue;
        if (!customer.days.contains(day.weekday)) continue;
        final slots = customer.scheduleTimesFor(day);
        for (final slot in slots) {
          final at = _scheduledTime(day, slot);
          if (at == null) continue;
          if (offset < 0 && isWalkStartWindowExpired(at, now)) continue;
          final alreadyRecorded = walks.any((walk) => _sameBookingWalk(walk, customer) &&
            walk.scheduledAt.year == at.year && walk.scheduledAt.month == at.month &&
            walk.scheduledAt.day == at.day && walk.scheduledAt.hour == at.hour &&
            walk.scheduledAt.minute == at.minute);
          final currentlyActive = activeWalk != null &&
            _sameBookingWalk(activeWalk!, customer) &&
            activeWalk!.scheduledAt.year == at.year &&
            activeWalk!.scheduledAt.month == at.month &&
            activeWalk!.scheduledAt.day == at.day &&
            activeWalk!.scheduledAt.hour == at.hour &&
            activeWalk!.scheduledAt.minute == at.minute;
          final alreadyQueued = result.any((item) => item.customer.id == customer.id && item.customer.bookingId == customer.bookingId &&
            item.at.year == at.year && item.at.month == at.month && item.at.day == at.day &&
            item.at.hour == at.hour && item.at.minute == at.minute);
          if (!alreadyRecorded && !currentlyActive && !alreadyQueued) {
            // Include today's past slots so a missed-start alert can appear when the app reopens.
            result.add((customer: customer, at: at));
          }
        }
      }
    }
    _appendMakeUpCandidates(result, now, daysAhead, includePreviousDayStartWindow: true);
    result.sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  List<({WalkCustomer customer, DateTime at})> upcoming({int daysAhead = 7, bool includePreviousDayStartWindow = false}) {
    final now = BusinessTime.now();
    final result = <({WalkCustomer customer, DateTime at})>[];
    for (final entry in _scheduledCustomers()) {
      final c = entry.customer;
      final firstOffset = includePreviousDayStartWindow ? -1 : 0;
      for (var offset = firstOffset; offset < daysAhead; offset++) {
        final day = BusinessTime.at(now.year, now.month, now.day).add(Duration(days: offset));
        if (day.isBefore(BusinessTime.at(entry.startDate.year, entry.startDate.month, entry.startDate.day))) continue;
        if (entry.endDate != null && day.isAfter(BusinessTime.at(entry.endDate!.year, entry.endDate!.month, entry.endDate!.day))) continue;
        if (!c.days.contains(day.weekday)) continue;
        final slots = c.scheduleTimesFor(day);
        for (final slot in slots) {
          final at = _scheduledTime(day, slot);
          if (at == null) continue;
          if (offset < 0 && isWalkStartWindowExpired(at, now)) continue;
          final currentlyActive = activeWalk != null && _sameBookingWalk(activeWalk!, c) &&
            activeWalk!.scheduledAt.year == at.year && activeWalk!.scheduledAt.month == at.month &&
            activeWalk!.scheduledAt.day == at.day && activeWalk!.scheduledAt.hour == at.hour &&
            activeWalk!.scheduledAt.minute == at.minute;
          final already = walks.any((w) => _sameBookingWalk(w, c) &&
            w.scheduledAt.year == at.year && w.scheduledAt.month == at.month &&
            w.scheduledAt.day == at.day && w.scheduledAt.hour == at.hour &&
            w.scheduledAt.minute == at.minute);
          final alreadyQueued = result.any((item) => item.customer.id == c.id && item.customer.bookingId == c.bookingId &&
            item.at.year == at.year && item.at.month == at.month && item.at.day == at.day &&
            item.at.hour == at.hour && item.at.minute == at.minute);
          if (!already && !currentlyActive && !alreadyQueued) result.add((customer: c, at: at));
        }
      }
    }
    _appendMakeUpCandidates(result, now, daysAhead, includePreviousDayStartWindow: includePreviousDayStartWindow);
    result.sort((a,b) => a.at.compareTo(b.at));
    return result;
  }

  void _appendMakeUpCandidates(List<({WalkCustomer customer, DateTime at})> result,
    DateTime now, int daysAhead, {required bool includePreviousDayStartWindow}) {
    final baseDay = BusinessTime.at(now.year, now.month, now.day);
    for (final booking in bookings.where((item) => item.isOpen && item.makeUpWalks.isNotEmpty)) {
      final foundCustomers = customers.where((item) => item.id == booking.customerId).toList();
      if (foundCustomers.isEmpty || !foundCustomers.first.active) continue;
      final base = foundCustomers.first;
      final foundPets = base.customerPets.where((item) => item.id == booking.petId).toList();
      final pet = foundPets.isEmpty ? base.customerPets.first : foundPets.first;
      final customer = WalkCustomer(
        id: base.id, name: base.name, phone: base.phone, address: base.address,
        addressFlat: base.addressFlat, addressSociety: base.addressSociety, addressArea: base.addressArea,
        addressCity: base.addressCity, addressPin: base.addressPin, pets: [pet],
        petName: booking.petName.isNotEmpty ? booking.petName : pet.name, breed: pet.breed,
        age: pet.age, notes: pet.notes, fee: booking.fee, days: booking.days, time: booking.time,
        eveningTime: booking.eveningTime, walkSession: booking.walkSession, billingPlan: booking.billingPlan,
        sundaySession: booking.sundaySession, customTimes: booking.customTimes,
        scheduleOverrides: booking.scheduleOverrides, bookingId: booking.id,
        durationMinutes: booking.durationMinutes, active: true,
      );
      for (final item in booking.makeUpWalks) {
        final at = BusinessTime.tryParse(item['scheduledAt']?.toString());
        if (at == null) continue;
        final offset = BusinessTime.at(at.year, at.month, at.day).difference(baseDay).inDays;
        if (offset < (includePreviousDayStartWindow ? -1 : 0) || offset >= daysAhead) continue;
        final sourceAt = BusinessTime.tryParse(item['sourceAt']?.toString());
        final makeupCustomer = customer.copyWith(isMakeUp: true, makeUpFor: sourceAt);
        final recorded = walks.any((walk) => _sameBookingWalk(walk, makeupCustomer) && WalkStatusEngine.sameScheduledSlot(walk.scheduledAt, at));
        final active = activeWalk != null && _sameBookingWalk(activeWalk!, makeupCustomer) && WalkStatusEngine.sameScheduledSlot(activeWalk!.scheduledAt, at);
        final queued = result.any((entry) => entry.customer.id == makeupCustomer.id && entry.customer.bookingId == makeupCustomer.bookingId && WalkStatusEngine.sameScheduledSlot(entry.at, at));
        if (!recorded && !active && !queued && !(offset < 0 && isWalkStartWindowExpired(at, now))) {
          result.add((customer: makeupCustomer, at: at));
        }
      }
    }
  }
  Future<void> updateActiveWalkNotes(String value) {
    _activeNotesWrite = _activeNotesWrite
        .catchError((Object error) {
          debugPrint('Previous live-walk note save failed: $error');
        })
        .then((_) async {
          await _serializeCloudWrite(() async {
            await _reconcileIfNeeded();
            final current = activeWalk;
            if (current == null) return;
            final previousNotes = current.notes;
            activeWalk = current.copyWith(notes: value);
            try {
              await _saveUnlocked();
            } catch (_) {
              final latest = activeWalk;
              if (latest != null && latest.id == current.id && latest.notes == value) {
                activeWalk = latest.copyWith(notes: previousNotes);
                notifyListeners();
              }
              rethrow;
            }
          });
        });
    return _activeNotesWrite;
  }

  Future<void> markCustomerUnavailable(WalkCustomer customer, DateTime scheduledAt, String reason) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final now = BusinessTime.now();
      await WalkNotificationService.instance.cancelForWalk(customer, scheduledAt);
      final record = WalkRecord(
        id: _nextWalkId(), customerId: customer.id,
        customerName: customer.name, petName: customer.petName,
        bookingId: customer.bookingId, scheduledAt: scheduledAt,
        startedAt: scheduledAt, finishedAt: now, customerUnavailable: true,
        unavailableReason: WalkStatusEngine.normalizeUnavailableReason(reason),
        status: WalkStatusEngine.unavailableStatus,
      );
      final previous = walks;
      walks = [record, ...walks.where((walk) => walk.id != record.id)];
      try {
        await _saveUnlocked();
      } catch (_) {
        walks = previous;
        notifyListeners();
        try {
          await WalkNotificationService.instance.sync(this);
        } catch (error) {
          debugPrint('Notification refresh after unavailable-save failure failed: $error');
        }
        rethrow;
      }
    });
  }


  /// Add a one-time Make-up Walk to its original booking without changing billing.
  /// The original scheduled walk / Missed record is intentionally preserved.
  /// Sunday limits are counted independently for each source booking.
  Future<DateTime> rescheduleWalk({
    required WalkCustomer customer,
    required DateTime sourceAt,
    required DateTime targetAt,
  }) async {
    final day = BusinessTime.at(targetAt.year, targetAt.month, targetAt.day);
    final time = '${targetAt.hour.toString().padLeft(2, '0')}:${targetAt.minute.toString().padLeft(2, '0')}';

    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();

      WalkCustomer? sourceCustomer;
      for (final item in customers) {
        if (item.id == customer.id) { sourceCustomer = item; break; }
      }
      WalkBooking? sourceBooking;
      for (final item in bookings) {
        if (item.customerId != customer.id) continue;
        if (customer.bookingId.isNotEmpty && item.id == customer.bookingId) {
          sourceBooking = item;
          break;
        }
        if (sourceBooking == null && item.isOpen) sourceBooking = item;
      }

      // A stable booking key keeps the Sunday quota separate per booking,
      // including when one customer has more than one booking over time.
      final sourceBookingId = sourceBooking?.id ??
          (customer.bookingId.isNotEmpty ? customer.bookingId : 'legacy-${customer.id}');
      final sourceWalk = walks.where((walk) => walk.customerId == customer.id &&
        (walk.bookingId == sourceBookingId ||
          (walk.bookingId.isEmpty && sourceBookingId.startsWith('legacy-'))) &&
        walk.scheduledAt == sourceAt).toList();
      final sourceWalkId = sourceWalk.isEmpty
        ? '${customer.id}_${sourceBookingId}_${sourceAt.microsecondsSinceEpoch}'
        : sourceWalk.first.id;
      final existingMakeups = sourceBooking?.makeUpWalks ?? const <Map<String, dynamic>>[];
      final sameSourceMakeup = existingMakeups.where((item) => item['sourceWalkId'] == sourceWalkId).toList();
      final duplicateIssue = WalkStatusEngine.makeUpDuplicateIssue(
        alreadyCreated: sameSourceMakeup.isNotEmpty,
      );
      if (duplicateIssue != null) {
        final existing = sameSourceMakeup.first;
        final existingAt = BusinessTime.tryParse(existing['scheduledAt']?.toString());
        final existingDate = existingAt == null ? '-' : '${existingAt.day.toString().padLeft(2, '0')}/${existingAt.month.toString().padLeft(2, '0')}/${existingAt.year}';
        throw StateError('इस पुरानी वॉक को पहले ही $existingDate पर Make-up Walk पहले से बनाई जा चुकी है।');
      }

      final duration = sourceBooking?.durationMinutes ?? sourceCustomer?.durationMinutes ?? customer.durationMinutes;
      final targetEnd = targetAt.add(Duration(minutes: duration));
      final conflicts = <({String name, DateTime at, int duration})>[];
      for (final entry in _scheduledCustomers()) {
        if (day.isBefore(BusinessTime.at(entry.startDate.year, entry.startDate.month, entry.startDate.day))) continue;
        if (entry.endDate != null && day.isAfter(BusinessTime.at(entry.endDate!.year, entry.endDate!.month, entry.endDate!.day))) continue;
        if (!entry.customer.days.contains(day.weekday)) continue;
        for (final slot in entry.customer.scheduleTimesFor(day)) {
          final scheduledAt = _scheduledTime(day, slot);
          if (scheduledAt == null) continue;
          final isSourceBooking = entry.customer.bookingId == sourceBookingId ||
            (sourceBookingId == 'legacy-${customer.id}' && entry.customer.bookingId.isEmpty);
          final isSourceWalk = isSourceBooking && entry.customer.id == customer.id &&
            scheduledAt.year == sourceAt.year && scheduledAt.month == sourceAt.month &&
            scheduledAt.day == sourceAt.day && scheduledAt.hour == sourceAt.hour &&
            scheduledAt.minute == sourceAt.minute;
          if (isSourceWalk) continue;
          final otherEnd = scheduledAt.add(Duration(minutes: entry.customer.durationMinutes));
          if (WalkStatusEngine.intervalsOverlap(
            firstStart: targetAt, firstEnd: targetEnd,
            secondStart: scheduledAt, secondEnd: otherEnd,
          )) {
            conflicts.add((name: entry.customer.name, at: scheduledAt, duration: entry.customer.durationMinutes));
          }
        }
      }

      // One-off make-up slots also occupy time, even when their day is normally off.
      for (final booking in bookings) {
        for (final item in booking.makeUpWalks) {
          final existingAt = BusinessTime.tryParse(item['scheduledAt']?.toString());
          if (existingAt == null || item['sourceWalkId'] == sourceWalkId) continue;
          final existingEnd = existingAt.add(Duration(minutes: booking.durationMinutes));
          if (WalkStatusEngine.intervalsOverlap(
            firstStart: targetAt, firstEnd: targetEnd,
            secondStart: existingAt, secondEnd: existingEnd,
          )) {
            conflicts.add((name: customer.name, at: existingAt, duration: booking.durationMinutes));
          }
        }
      }

      // Also protect time occupied by real walk records. This matters when a
      // booking has since been closed/edited and is no longer in the schedule.
      for (final walk in walks) {
        if (walk.status != WalkStatusEngine.completedStatus || walk.finishedAt == null) continue;
        final actualStart = walk.startedAt;
        final actualEnd = walk.finishedAt!;
        if (WalkStatusEngine.intervalsOverlap(
          firstStart: targetAt, firstEnd: targetEnd,
          secondStart: actualStart, secondEnd: actualEnd,
        )) {
          final actualMinutes = actualEnd.difference(actualStart).inMinutes;
          conflicts.add((
            name: walk.customerName,
            at: actualStart,
            duration: actualMinutes > 0 ? actualMinutes : duration,
          ));
        }
      }

      // An in-progress walk also occupies its scheduled duration.
      final runningWalk = activeWalk;
      if (runningWalk != null) {
        WalkBooking? runningBooking;
        for (final item in bookings) {
          if (item.id == runningWalk.bookingId && item.customerId == runningWalk.customerId) {
            runningBooking = item;
            break;
          }
        }
        WalkCustomer? runningCustomer;
        for (final item in customers) {
          if (item.id == runningWalk.customerId) {
            runningCustomer = item;
            break;
          }
        }
        final runningDuration = runningBooking?.durationMinutes ??
            runningCustomer?.durationMinutes ?? duration;
        final runningEnd = runningWalk.scheduledAt.add(Duration(minutes: runningDuration));
        if (WalkStatusEngine.intervalsOverlap(
          firstStart: targetAt, firstEnd: targetEnd,
          secondStart: runningWalk.scheduledAt, secondEnd: runningEnd,
        )) {
          conflicts.add((
            name: runningWalk.customerName,
            at: runningWalk.scheduledAt,
            duration: runningDuration,
          ));
        }
      }

      if (conflicts.isNotEmpty) {
        conflicts.sort((a, b) => a.at.compareTo(b.at));
        final conflict = conflicts.first;
        final hh = conflict.at.hour.toString().padLeft(2, '0');
        final mm = conflict.at.minute.toString().padLeft(2, '0');
        throw StateError('इस समय ${conflict.name} की वॉक पहले से शेड्यूल है ($hh:$mm, ${conflict.duration} मिनट)। कृपया दूसरा समय चुनें।');
      }

      final sundayMakeupsForBooking = existingMakeups.where((item) {
        final existingAt = BusinessTime.tryParse(item['scheduledAt']?.toString());
        return existingAt != null && BusinessTime.isSameDay(existingAt, day);
      }).length;
      final quotaIssue = WalkStatusEngine.sundayMakeUpQuotaIssue(
        isSunday: day.weekday == DateTime.sunday,
        existingForSourceBookingAndDay: sundayMakeupsForBooking,
      );
      if (quotaIssue != null) {
          throw StateError('इस Booking की इस रविवार के लिए 2 Make-up Walks पहले से शेड्यूल हैं। तीसरी Walk के लिए कोई दूसरा दिन चुनें।');
        }
      }

      final previous = bookings;
      final previousWalks = walks;
      final parent = sourceBooking ?? WalkBooking(
        id: sourceBookingId, customerId: customer.id,
        billingPlan: sourceCustomer?.billingPlan ?? customer.billingPlan,
        startDate: BusinessTime.at(2000), fee: sourceCustomer?.fee ?? customer.fee,
        days: sourceCustomer?.days ?? customer.days, time: sourceCustomer?.time ?? customer.time,
        eveningTime: sourceCustomer?.eveningTime ?? customer.eveningTime,
        walkSession: sourceCustomer?.walkSession ?? customer.walkSession,
        sundaySession: sourceCustomer?.sundaySession ?? customer.sundaySession,
        durationMinutes: duration, customTimes: sourceCustomer?.customTimes ?? customer.customTimes,
        scheduleOverrides: sourceCustomer?.scheduleOverrides ?? customer.scheduleOverrides,
        petId: sourceCustomer?.customerPets.first.id ?? customer.customerPets.first.id,
        petName: sourceCustomer?.customerPets.first.name ?? customer.petName,
      );
      final makeupEntry = <String, dynamic>{
        'scheduledAt': BusinessTime.serializeWall(targetAt),
        'sourceAt': BusinessTime.serializeWall(sourceAt),
        'sourceWalkId': sourceWalkId,
      };
      final updatedParent = parent.copyWith(
        makeUpWalks: [...parent.makeUpWalks, makeupEntry], updatedAt: BusinessTime.now(),
      );
      bookings = [...bookings.where((item) => item.id != sourceBookingId), updatedParent];
      // A Late scheduled slot has no walk record yet. Persist its source as
      // Rescheduled so it disappears from Today/Upcoming while remaining in History.
      final hasSourceRecord = walks.any((walk) => WalkStatusEngine.isSourceWalk(
        walkCustomerId: walk.customerId, walkBookingId: walk.bookingId,
        walkScheduledAt: walk.scheduledAt, customerId: customer.id,
        bookingId: sourceBookingId, sourceAt: sourceAt,
      ));
      if (!hasSourceRecord) {
        final source = sourceCustomer ?? customer;
        walks = [
          WalkRecord(
            id: _nextWalkId(),
            customerId: customer.id,
            customerName: source.name,
            petName: sourceBooking?.petName.isNotEmpty == true ? sourceBooking!.petName : customer.petName,
            bookingId: sourceBookingId,
            scheduledAt: sourceAt,
            startedAt: sourceAt,
            finishedAt: BusinessTime.now(),
            rescheduledFor: targetAt,
            status: WalkStatusEngine.rescheduledStatus,
          ),
          ...walks,
        ];
      } else {
        walks = walks.map((walk) {
          final matchesSource = WalkStatusEngine.isSourceWalk(
            walkCustomerId: walk.customerId, walkBookingId: walk.bookingId,
            walkScheduledAt: walk.scheduledAt, customerId: customer.id,
            bookingId: sourceBookingId, sourceAt: sourceAt,
          );
          return matchesSource
            ? walk.copyWith(status: WalkStatusEngine.rescheduledStatus, rescheduledFor: targetAt)
            : walk;
        }).toList();
      }
      try {
        await _saveUnlocked();
      } catch (_) {
        bookings = previous;
        walks = previousWalks;
        notifyListeners();
        rethrow;
      }
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('Make-up walk scheduled; notification refresh failed: $error');
      }
    });
    return BusinessTime.at(day.year, day.month, day.day, targetAt.hour, targetAt.minute);
  }

  Future<void> changeScheduledWalkTime({
    required WalkCustomer customer,
    required DateTime scheduledAt,
    required DateTime newAt,
    required String reason,
  }) async {
    final now = BusinessTime.now();
    final inputIssue = WalkStatusEngine.scheduledTimeChangeInputIssue(
      scheduledAt: scheduledAt, newAt: newAt, reason: reason, now: now,
    );
    switch (inputIssue) {
      case 'time_change_same_date_required':
        throw StateError('One-off time changes must stay on the same date.');
      case 'time_change_reason_required':
        throw StateError('Please enter a reason for the time change.');
      case 'time_change_same_slot':
        throw StateError('Choose a different time.');
      case 'time_change_must_be_future':
        throw StateError('Choose a future time.');
      case 'time_change_outside_session':
        throw StateError('Choose a time within its session deadline (Morning 11 AM, Afternoon 5 PM, Evening 10 PM).');
    }
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      var bookingIndex = bookings.indexWhere((item) =>
        item.id == customer.bookingId && item.customerId == customer.id && item.isOpen);
      if (bookingIndex < 0 && customer.bookingId.isEmpty) {
        bookingIndex = bookings.indexWhere((item) =>
          item.id == 'legacy-${customer.id}' &&
          item.customerId == customer.id && item.isOpen);
      }
      var isNewLegacyBooking = false;
      late final WalkBooking booking;
      if (bookingIndex >= 0) {
        booking = bookings[bookingIndex];
      } else if (customer.bookingId.isEmpty &&
          !bookings.any((item) => item.customerId == customer.id)) {
        // Older customer-only records have no WalkBooking yet. Promote the
        // existing recurring schedule into its stable legacy booking so a
        // one-date override can be persisted without changing the customer.
        booking = WalkBooking(
          id: 'legacy-${customer.id}',
          customerId: customer.id,
          billingPlan: customer.billingPlan,
          startDate: BusinessTime.at(2000),
          fee: customer.fee,
          days: customer.days,
          time: customer.time,
          eveningTime: customer.eveningTime,
          walkSession: customer.walkSession,
          sundaySession: customer.sundaySession,
          durationMinutes: customer.durationMinutes,
          customTimes: customer.customTimes,
          scheduleOverrides: customer.scheduleOverrides,
          petId: customer.customerPets.first.id,
          petName: customer.petName.isNotEmpty ? customer.petName : customer.customerPets.first.name,
        );
        isNewLegacyBooking = true;
      } else {
        throw StateError('The active booking could not be found.');
      }
      final handled = walks.any((walk) =>
        _sameBookingWalk(walk, customer) &&
        WalkStatusEngine.sameScheduledSlot(walk.scheduledAt, scheduledAt));
      final active = activeWalk != null &&
        _sameBookingWalk(activeWalk!, customer) &&
        activeWalk!.scheduledAt.year == scheduledAt.year &&
        activeWalk!.scheduledAt.month == scheduledAt.month &&
        activeWalk!.scheduledAt.day == scheduledAt.day &&
        activeWalk!.scheduledAt.hour == scheduledAt.hour &&
        activeWalk!.scheduledAt.minute == scheduledAt.minute;
      final sourceIssue = WalkStatusEngine.scheduledTimeChangeSourceIssue(
        alreadyHandled: handled, active: active,
        sourceDeadlinePassed: now.isAfter(WalkStatusEngine.startDeadlineAt(scheduledAt)),
      );
      if (sourceIssue == 'time_change_walk_already_handled') {
        throw StateError('This walk has already started or has a recorded status and cannot be changed.');
      }
      if (sourceIssue == 'time_change_source_missed') {
        throw StateError('This walk is already Missed and cannot be changed.');
      }
      final targetEnd = newAt.add(Duration(minutes: booking.durationMinutes));
      final day = BusinessTime.at(newAt.year, newAt.month, newAt.day);
      for (final entry in _scheduledCustomers()) {
        final other = entry.customer;
        if (day.isBefore(BusinessTime.at(entry.startDate.year, entry.startDate.month, entry.startDate.day)) ||
            (entry.endDate != null && day.isAfter(BusinessTime.at(entry.endDate!.year, entry.endDate!.month, entry.endDate!.day))) ||
            !other.days.contains(day.weekday)) continue;
        for (final slot in other.scheduleTimesFor(day)) {
          final otherAt = _scheduledTime(day, slot);
          if (otherAt == null) continue;
          if (other.bookingId == customer.bookingId &&
              otherAt.hour == scheduledAt.hour && otherAt.minute == scheduledAt.minute) continue;
          final otherEnd = otherAt.add(Duration(minutes: other.durationMinutes));
          if (newAt.isBefore(otherEnd) && otherAt.isBefore(targetEnd)) {
            throw StateError('This time overlaps another scheduled walk for ${other.petName.isEmpty ? other.name : other.petName}.');
          }
        }
      }
      final overrides = booking.scheduleOverrides.map((item) => Map<String, dynamic>.from(item)).toList();
      DateTime originalAt = scheduledAt;
      final existingIndex = overrides.indexWhere((item) {
        final replacement = BusinessTime.tryParse(item['newAt'] as String?);
        return replacement != null && replacement.year == scheduledAt.year &&
          replacement.month == scheduledAt.month && replacement.day == scheduledAt.day &&
          replacement.hour == scheduledAt.hour && replacement.minute == scheduledAt.minute;
      });
      if (existingIndex >= 0) {
        originalAt = BusinessTime.parse(overrides[existingIndex]['originalAt'] as String);
        overrides.removeAt(existingIndex);
      }
      final originalSession = originalAt.hour < 12 ? 'morning' : originalAt.hour < 17 ? 'afternoon' : 'evening';
      final newSession = newAt.hour < 12 ? 'morning' : newAt.hour < 17 ? 'afternoon' : 'evening';
      overrides.add({
        'originalAt': BusinessTime.serializeWall(originalAt),
        'newAt': BusinessTime.serializeWall(newAt),
        'originalSession': originalSession,
        'newSession': newSession,
        'reason': reason.trim(),
        'updatedAt': BusinessTime.serialize(now),
      });
      final updated = booking.copyWith(scheduleOverrides: overrides, updatedAt: now);
      final previous = bookings;
      final nextBookings = [...bookings];
      if (isNewLegacyBooking) {
        nextBookings.add(updated);
      } else {
        nextBookings[bookingIndex] = updated;
      }
      bookings = nextBookings;
      try {
        await _saveUnlocked();
      } catch (_) {
        bookings = previous;
        notifyListeners();
        rethrow;
      }
      try {
        await WalkNotificationService.instance.sync(this);
      } catch (error) {
        debugPrint('One-off walk time saved; notification refresh failed: $error');
      }
    });
  }

  Future<void> markWalkMissed(WalkCustomer customer, DateTime scheduledAt) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final existing = walks.any((walk) =>
        _sameBookingWalk(walk, customer) &&
        WalkStatusEngine.sameScheduledSlot(walk.scheduledAt, scheduledAt));
      if (WalkStatusEngine.missedTransitionIssue(slotAlreadyHandled: existing) != null) return;
      final now = BusinessTime.now();
      final record = WalkRecord(
        id: _nextWalkId(),
        customerId: customer.id, customerName: customer.name,
        petName: customer.petName, bookingId: customer.bookingId,
        scheduledAt: scheduledAt, startedAt: scheduledAt,
        finishedAt: now, status: WalkStatusEngine.missedStatus,
      );
      final previous = walks;
      walks = [record, ...walks];
      try {
        await _saveUnlocked();
      } catch (_) {
        walks = previous;
        notifyListeners();
        rethrow;
      }
    });
  }

  /// Any untouched scheduled walk becomes Missed after its session deadline.
  /// The timestamp is the exact session deadline, even if the
  /// app was closed and this fallback runs later.
  /// Backfill untouched scheduled walks as Missed after their four-hour
  /// start window. Scan a bounded 370-day history so missed days are recovered
  /// when the app has been closed, without an unbounded legacy-booking loop.
  Future<void> markOverdueMorningWalksMissed() async {
    final now = BusinessTime.now();
    final today = BusinessTime.at(now.year, now.month, now.day);
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      // Historical backfill is needed once per app day; today's cutoff is
      // still checked every minute by the existing timer.
      final backfillAlreadyDone = _lastMissedHistoryBackfillDay == today;
      final firstDay = backfillAlreadyDone
          ? today
          : today.subtract(const Duration(days: 370));
      final pending = <WalkRecord>[];
      for (final entry in _scheduledCustomers()) {
        final customer = entry.customer;
        for (var offset = 0; offset <= 370; offset++) {
          final day = firstDay.add(Duration(days: offset));
          if (!customer.days.contains(day.weekday)) continue;
          if (day.isBefore(BusinessTime.at(entry.startDate.year, entry.startDate.month, entry.startDate.day))) continue;
          if (entry.endDate != null &&
              day.isAfter(BusinessTime.at(entry.endDate!.year, entry.endDate!.month, entry.endDate!.day))) continue;
          for (final slot in customer.scheduleTimesFor(day)) {
            final at = _scheduledTime(day, slot);
            if (at == null) continue;
            final cutoff = WalkStatusEngine.startDeadlineAt(at);
            if (!WalkStatusEngine.isStartWindowExpired(at, now)) continue;
            final alreadyHandled = walks.any((walk) =>
              _sameBookingWalk(walk, customer) &&
              WalkStatusEngine.sameScheduledSlot(walk.scheduledAt, at));
            final alreadyPending = pending.any((walk) =>
              _sameBookingWalk(walk, customer) &&
              WalkStatusEngine.sameScheduledSlot(walk.scheduledAt, at));
            final active = activeWalk != null &&
              _sameBookingWalk(activeWalk!, customer) &&
              WalkStatusEngine.sameScheduledSlot(activeWalk!.scheduledAt, at);
            if (alreadyHandled || alreadyPending || active) continue;
            pending.add(WalkRecord(
              id: _nextWalkId(additional: pending.map((item) => item.id)),
              customerId: customer.id, customerName: customer.name,
              petName: customer.petName, bookingId: customer.bookingId,
              scheduledAt: at, startedAt: at, finishedAt: cutoff,
              status: WalkStatusEngine.missedStatus,
            ));
          }
        }
      }
      if (pending.isEmpty) {
        _lastMissedHistoryBackfillDay = today;
        return;
      }
      final previous = walks;
      walks = [...pending, ...walks];
      try {
        await _saveUnlocked();
        await WalkNotificationService.instance.sync(this);
        _lastMissedHistoryBackfillDay = today;
      } catch (_) {
        walks = previous;
        notifyListeners();
        rethrow;
      }
    });
  }

  Future<void> startWalk(WalkCustomer customer, DateTime scheduledAt) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      if (activeWalk != null) return;
      final pending = _pendingStartWalk;
      if (pending != null &&
          (pending.customerId != customer.id || pending.bookingId != customer.bookingId || pending.scheduledAt != scheduledAt)) {
        throw StateError('Retry the previously requested walk start before starting another walk.');
      }
      final now = BusinessTime.now();
      final existing = walks.where((walk) =>
        _sameBookingWalk(walk, customer) &&
        WalkStatusEngine.sameScheduledSlot(walk.scheduledAt, scheduledAt)).toList();
      if (existing.isNotEmpty &&
          (pending == null || existing.first.id != pending.id)) {
        throw StateError(existing.first.status == WalkStatusEngine.missedStatus
          ? 'This walk is Missed because its session start deadline has passed.'
          : 'A record already exists for this scheduled walk.');
      }
      if (WalkStatusEngine.startWindowIssue(scheduledAt, now) == 'too_early') {
        throw StateError('This walk can be started from ' + walkStartAvailableAt(scheduledAt).toLocal().toString() + ' only.');
      }
      final cutoff = WalkStatusEngine.startDeadlineAt(scheduledAt);
      if (WalkStatusEngine.startWindowIssue(scheduledAt, now) == 'deadline_passed') {
        final missed = WalkRecord(
          id: _nextWalkId(),
          customerId: customer.id, customerName: customer.name,
          petName: customer.petName, bookingId: customer.bookingId,
          scheduledAt: scheduledAt, startedAt: scheduledAt,
          finishedAt: cutoff, status: WalkStatusEngine.missedStatus,
          isMakeUp: customer.isMakeUp, makeUpFor: customer.makeUpFor,
        );
        final previous = walks;
        walks = [missed, ...walks];
        try {
          await _saveUnlocked();
        } catch (_) {
          walks = previous;
          notifyListeners();
          rethrow;
        }
        throw StateError('इस वॉक की अंतिम Start Deadline निकल चुकी है। यह अब Missed है।');
      }
      await WalkNotificationService.instance.cancelForWalk(customer, scheduledAt);
      final record = pending ?? WalkRecord(
        id: _nextWalkId(), customerId: customer.id,
        customerName: customer.name, petName: customer.petName,
        bookingId: customer.bookingId,
        scheduledAt: scheduledAt, startedAt: now,
        isMakeUp: customer.isMakeUp, makeUpFor: customer.makeUpFor,
      );
      _pendingStartWalk = record;
      activeWalk = record;
      try {
        await _saveUnlocked();
        _pendingStartWalk = null;
      } catch (_) {
        // The server may have committed before the response was lost. Keep the
        // same record ID so a retry safely upserts instead of creating a second walk.
        activeWalk = null;
        notifyListeners();
        try {
          await WalkNotificationService.instance.sync(this);
        } catch (error) {
          debugPrint('Notification refresh after start failure failed: $error');
        }
        rethrow;
      }
    });
  }

  Future<void> updateActiveWalkReliefCount({required bool pee, required int delta}) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final current = activeWalk;
      if (current == null || (delta != 1 && delta != -1)) return;
      final next = pee
          ? (current.peeCount + delta).clamp(0, 999).toInt()
          : (current.poopCount + delta).clamp(0, 999).toInt();
      activeWalk = current.copyWith(peeCount: pee ? next : current.peeCount,
          poopCount: pee ? current.poopCount : next);
      try {
        await _saveUnlocked();
      } catch (_) {
        activeWalk = current;
        notifyListeners();
        rethrow;
      }
    });
  }

  Future<void> addGpsPoint(
    double latitude,
    double longitude,
    double accuracy, {
    DateTime? recordedAt,
  }) async {
    if (!latitude.isFinite || latitude.abs() > 90 ||
        !longitude.isFinite || longitude.abs() > 180 ||
        !accuracy.isFinite || accuracy < 0 || accuracy > 25) {
      throw ArgumentError('Invalid GPS route point.');
    }
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final current = activeWalk;
      if (current == null) return;
      final timestamp = BusinessTime.serialize(recordedAt ?? BusinessTime.now());
      // A request may have reached D1 even when its response timed out. The
      // GPS tracker retries the same Position; its timestamp makes that retry
      // idempotent after the Cloud snapshot has been reloaded.
      if (current.route.any((point) => point['recordedAt'] == timestamp)) return;
      final points = <Map<String, dynamic>>[
        ...current.route,
        {
          'lat': latitude,
          'lon': longitude,
          'accuracy': accuracy,
          'recordedAt': timestamp,
        },
      ];
      var distance = current.distanceMeters;
      if (current.route.isNotEmpty) {
        final last = current.route.last;
        final meters = Geolocator.distanceBetween(last['lat']!, last['lon']!, latitude, longitude);
        if (meters >= 2 && meters <= 100) distance += meters;
      }
      activeWalk = current.copyWith(route: points, distanceMeters: distance);
      try {
        await _saveUnlocked();
      } catch (_) {
        activeWalk = current;
        notifyListeners();
        rethrow;
      }
    });
  }

  Future<void> finishWalk({String notes = ''}) async {
    await _activeNotesWrite;
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final current = activeWalk;
      if (current == null) return;
      final pending = _pendingFinishWalk;
      final ended = BusinessTime.now();
      final done = pending != null && pending.id == current.id
          ? pending.copyWith(
              distanceMeters: current.distanceMeters,
              notes: notes,
              route: current.route,
              peeCount: current.peeCount,
              poopCount: current.poopCount,
            )
          : current.copyWith(
              finishedAt: ended,
              durationSeconds: WalkStatusEngine.completedDurationSeconds(current.startedAt, ended),
              notes: notes,
            );
      final previousWalks = walks;
      _pendingFinishWalk = done;
      walks = [done, ...walks.where((walk) => walk.id != done.id)];
      activeWalk = null;
      try {
        await _saveUnlocked();
        _pendingFinishWalk = null;
      } catch (_) {
        // Preserve the completed record and its ID for a safe retry. The Cloud
        // may already have committed even when the client lost the response.
        walks = previousWalks;
        activeWalk = current;
        notifyListeners();
        rethrow;
      }
    });
  }
}
