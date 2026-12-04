import 'dart:convert';
import '../data/app_data.dart';
import '../data/finance_data.dart';
import 'auth_service.dart';
import 'cloud_data_gateway.dart';
import 'walk_gps_tracker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CloudSyncSummary {
  const CloudSyncSummary({
    required this.customers,
    required this.bookings,
    required this.walks,
    required this.routePoints,
    required this.payments,
    required this.expenses,
    required this.batches,
  });
  final int customers, bookings, walks, routePoints, payments, expenses, batches;
}

class CloudSyncService {
  CloudSyncService._();
  static final CloudSyncService instance = CloudSyncService._();

  static const int _customerBatchSize = 10;
  static const int _bookingBatchSize = 10;
  static const int _financeBatchSize = 40;
  static const int _routeChunkSize = 100;
  static const String _lastAttemptKey = 'dojo_cloud_sync_last_attempt_v1';

  Future<Map<String, dynamic>> statusSnapshot(AppData appData) async {
    final finance = FinanceData();
    try {
      await finance.load();
      final remote = await CloudDataGateway.instance.syncStatus();
      final prefs = await SharedPreferences.getInstance();
      Map<String, dynamic> lastAttempt = {};
      final raw = prefs.getString(_lastAttemptKey);
      if (raw != null) {
        try { lastAttempt = Map<String, dynamic>.from(jsonDecode(raw) as Map); } catch (_) {}
      }
      final local = <String, int>{
        'customers': appData.customers.length,
        'bookings': appData.bookings.length,
        'walks': appData.walks.length + (appData.activeWalk != null && !appData.walks.any((w) => w.id == appData.activeWalk!.id) ? 1 : 0),
        'routePoints': [...appData.walks.map((w) => w.toJson()), if (appData.activeWalk != null && !appData.walks.any((w) => w.id == appData.activeWalk!.id)) appData.activeWalk!.toJson()].fold<int>(0, (sum, w) => sum + ((w['route'] as List?)?.length ?? 0)),
        'payments': finance.payments.length,
        'expenses': finance.expenses.length,
      };
      final counts = remote['counts'] is Map ? Map<String, dynamic>.from(remote['counts'] as Map) : <String, dynamic>{};
      final compareKeys = ['customers', 'bookings', 'walks', 'routePoints', 'payments', 'expenses'];
      final differences = <String, Map<String, int>>{};
      for (final key in compareKeys) {
        final cloudCount = (counts[key] as num?)?.toInt() ?? 0;
        if (local[key] != cloudCount) differences[key] = {'local': local[key]!, 'cloud': cloudCount};
      }
      return {...remote, 'localCounts': local, 'differences': differences, 'lastAttempt': lastAttempt};
    } finally { finance.dispose(); }
  }

  /// Fetch a validated Cloud snapshot and replace the app's in-memory business data.
  /// This is the Cloud-Only loading path; it never loads a local business-data snapshot.
  Future<Map<String, int>> loadCloudOnly(AppData appData, FinanceData financeData) async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server अभी Configure नहीं है।');
    }
    final cloud = await CloudDataGateway.instance.downloadAll();
    for (final key in const ['customers', 'bookings', 'walks', 'payments', 'expenses', 'deletions']) {
      if (cloud[key] is! List) throw FormatException('Cloud $key data is invalid');
    }
    // Decode and validate all collections before changing visible app state.
    for (final raw in cloud['customers'] as List) {
      if (raw is! Map) throw const FormatException('Invalid cloud customer record');
      WalkCustomer.fromJson(Map<String, dynamic>.from(raw));
    }
    for (final raw in cloud['bookings'] as List) {
      if (raw is! Map) throw const FormatException('Invalid cloud booking record');
      WalkBooking.fromJson(Map<String, dynamic>.from(raw));
    }
    for (final raw in cloud['walks'] as List) {
      if (raw is! Map) throw const FormatException('Invalid cloud walk record');
      WalkRecord.fromJson(Map<String, dynamic>.from(raw));
    }
    for (final key in const ['payments', 'expenses']) {
      for (final raw in cloud[key] as List) {
        if (raw is! Map) throw FormatException('Invalid cloud $key record');
        FinanceEntry.fromJson(Map<String, dynamic>.from(raw));
      }
    }
    await appData.replaceWithCloudData(cloud);
    await financeData.replaceWithCloudData(cloud);
    final walks = cloud['walks'] as List;
    return {
      'customers': (cloud['customers'] as List).length,
      'bookings': (cloud['bookings'] as List).length,
      'walks': walks.length,
      'payments': (cloud['payments'] as List).length,
      'expenses': (cloud['expenses'] as List).length,
    };
  }

  Future<Map<String, int>> restoreMerge(AppData appData) async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server अभी Configure नहीं है।');
    }
    final finance = FinanceData();
    try {
      await finance.load();
      final cloud = await CloudDataGateway.instance.downloadAll();

      // Validate the complete download before writing either local data store.
      List<dynamic> records(String key) {
        final value = cloud[key];
        if (value is! List) throw FormatException('Cloud $key data is invalid');
        return value;
      }
      void validate(String key, void Function(Map<String, dynamic>) decode) {
        for (final raw in records(key)) {
          if (raw is! Map) throw FormatException('Invalid cloud $key record');
          decode(Map<String, dynamic>.from(raw));
        }
      }
      validate('customers', (json) => WalkCustomer.fromJson(json));
      validate('bookings', (json) => WalkBooking.fromJson(json));
      validate('walks', (json) => WalkRecord.fromJson(json));
      validate('payments', (json) => FinanceEntry.fromJson(json));
      validate('expenses', (json) => FinanceEntry.fromJson(json));

      final previousApp = appData.exportBackup();
      final previousFinance = finance.exportBackup();
      final hadActiveWalk = appData.activeWalk != null;
      try {
        await appData.mergeCloudData(cloud);
        await finance.mergeCloudData(cloud);
      } catch (restoreError) {
        try {
          await appData.restoreBackup(previousApp, syncCloud: false);
          await finance.restoreBackup(previousFinance, syncCloud: false);
        } catch (rollbackError) {
          throw Exception('Cloud restore failed ($restoreError); local rollback also failed ($rollbackError).');
        }
        rethrow;
      }

      if (!hadActiveWalk && appData.activeWalk != null) {
        await WalkGpsTracker.instance.start(appData, requestPermission: false);
      }
      return {
        'customers': (cloud['customers'] as List).length,
        'bookings': (cloud['bookings'] as List).length,
        'walks': (cloud['walks'] as List).length,
        'payments': (cloud['payments'] as List).length,
        'expenses': (cloud['expenses'] as List).length,
      };
    } finally {
      finance.dispose();
    }
  }

  Future<CloudSyncSummary> syncAll(AppData appData) async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server अभी Configure नहीं है।');
    }
    final finance = FinanceData();
    try {
      await finance.load();
      final customers = appData.customers.map((item) => item.toJson()).toList();
      final bookings = appData.bookings.map((item) => item.toJson()).toList();
      final walks = appData.walks.map((item) => item.toJson()).toList();
      final activeWalk = appData.activeWalk;
      if (activeWalk != null && !walks.any((item) => item['id'] == activeWalk.id)) {
        walks.add(activeWalk.toJson());
      }
      final payments = finance.payments.map((item) => item.toJson()).toList();
      final expenses = finance.expenses.map((item) => item.toJson()).toList();

      final batches = <Map<String, dynamic>>[];
      for (var i = 0; i < customers.length; i += _customerBatchSize) {
        batches.add({
          'customers': customers.skip(i).take(_customerBatchSize).toList(),
        });
      }

      for (var i = 0; i < bookings.length; i += _bookingBatchSize) {
        batches.add({
          'bookings': bookings.skip(i).take(_bookingBatchSize).toList(),
        });
      }

      var routePoints = 0;
      for (final walk in walks) {
        final route = (walk['route'] as List? ?? const []);
        if (route.isEmpty) {
          final metadata = Map<String, dynamic>.from(walk)
            ..['route'] = <dynamic>[]
            ..['routeOffset'] = 0;
          batches.add({'walks': [metadata]});
          continue;
        }
        for (var offset = 0; offset < route.length; offset += _routeChunkSize) {
          final metadata = Map<String, dynamic>.from(walk)
            ..['route'] = route.skip(offset).take(_routeChunkSize).toList()
            ..['routeOffset'] = offset;
          batches.add({'walks': [metadata]});
          routePoints += (route.length - offset) > _routeChunkSize ? _routeChunkSize : route.length - offset;
        }
      }

      for (var i = 0; i < payments.length; i += _financeBatchSize) {
        batches.add({
          'payments': payments.skip(i).take(_financeBatchSize).toList(),
        });
      }
      for (var i = 0; i < expenses.length; i += _financeBatchSize) {
        batches.add({
          'expenses': expenses.skip(i).take(_financeBatchSize).toList(),
        });
      }
      if (batches.isEmpty) batches.add(<String, dynamic>{});

      for (var i = 0; i < batches.length; i++) {
        final batch = batches[i];
        final response = await CloudDataGateway.instance.syncBatch({
          ...batch,
          'complete': i == batches.length - 1,
        });
        final accepted = response['accepted'];
        if (accepted is! Map) {
          throw Exception('Cloud ने रिकॉर्ड स्वीकार करने की पुष्टि नहीं की।');
        }
        for (final type in const ['customers', 'bookings', 'walks', 'payments', 'expenses']) {
          final submitted = (batch[type] as List?)?.length ?? 0;
          if (submitted == 0) continue;
          final received = accepted[type];
          if (received is! num || received.toInt() != submitted) {
            throw Exception('Cloud Sync अधूरा: ' + type + ' के ' + submitted.toString() + ' में से ' + (received ?? 0).toString() + ' रिकॉर्ड स्वीकार हुए।');
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastAttemptKey, jsonEncode({'success': true, 'at': DateTime.now().toUtc().toIso8601String(), 'message': 'All batches accepted', 'batches': batches.length}));
      return CloudSyncSummary(
        customers: customers.length,
        bookings: bookings.length,
        walks: walks.length,
        routePoints: routePoints,
        payments: payments.length,
        expenses: expenses.length,
        batches: batches.length,
      );
    } catch (error) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastAttemptKey, jsonEncode({'success': false, 'at': DateTime.now().toUtc().toIso8601String(), 'message': error.toString()}));
      } catch (_) {}
      rethrow;
    } finally {
      finance.dispose();
    }
  }
}
