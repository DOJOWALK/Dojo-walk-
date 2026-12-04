import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../services/cloud_data_gateway.dart';
import '../utils/business_time.dart';

@immutable
class FinanceEntry {
  const FinanceEntry({required this.id, required this.title, required this.amount, required this.date, this.note = '', this.customerId, this.bookingId, this.paymentMethod = 'cash', this.paymentStatus = 'advance', this.createdAt, this.updatedAt});
  final String id;
  final String title;
  final int amount;
  final DateTime date;
  final String note;
  final String? customerId, bookingId;
  final String paymentMethod;
  final String paymentStatus;
  final DateTime? createdAt, updatedAt;

  FinanceEntry withAudit(DateTime now) => FinanceEntry(
    id: id, title: title, amount: amount, date: date, note: note,
    customerId: customerId, bookingId: bookingId,
    paymentMethod: paymentMethod, paymentStatus: paymentStatus,
    createdAt: createdAt ?? now, updatedAt: now,
  );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'amount': amount, 'date': BusinessTime.serializeWall(date), 'note': note, 'customerId': customerId, 'bookingId': bookingId, 'paymentMethod': paymentMethod, 'paymentStatus': paymentStatus, 'createdAt': createdAt == null ? null : BusinessTime.serialize(createdAt!), 'updatedAt': updatedAt == null ? null : BusinessTime.serialize(updatedAt!)};
  factory FinanceEntry.fromJson(Map<String, dynamic> json) => FinanceEntry(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    amount: (json['amount'] as num?)?.toInt() ?? 0,
    date: json['date'] == null ? BusinessTime.now() : BusinessTime.parse(json['date'] as String),
    note: json['note'] as String? ?? '',
    customerId: json['customerId'] as String?,
    bookingId: json['bookingId'] as String?,
    paymentMethod: json['paymentMethod'] as String? ?? 'cash',
    paymentStatus: json['paymentStatus'] as String? ?? 'advance',
    createdAt: BusinessTime.tryParse(json['createdAt'] as String?),
    updatedAt: BusinessTime.tryParse(json['updatedAt'] as String?),
  );
}

class FinanceData extends ChangeNotifier {
  static final ValueNotifier<int> _storageRevision = ValueNotifier<int>(0);
  late int _observedRevision;
  Future<void> _cloudWriteTail = Future<void>.value();
  bool _needsCloudReconciliation = false;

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

  FinanceData() {
    _observedRevision = _storageRevision.value;
    _storageRevision.addListener(_handleExternalSave);
  }

  void _handleExternalSave() {
    if (_storageRevision.value == _observedRevision) return;
    _observedRevision = _storageRevision.value;
    load().catchError((Object error) {
      // The originating Cloud write has already been accepted. A subsequent
      // refresh failure must not become an unhandled asynchronous exception.
      debugPrint('Finance refresh after Cloud write failed: $error');
    });
  }

  @override
  void dispose() {
    _storageRevision.removeListener(_handleExternalSave);
    super.dispose();
  }

  List<FinanceEntry> payments = [];
  List<FinanceEntry> expenses = [];
  final Map<String, String> _cloudFingerprints = {};

  /// Tell open FinanceData instances to reload after a related multi-record
  /// Cloud batch was accepted outside this class.
  static void notifyExternalCloudWrite() {
    _storageRevision.value++;
  }

  Future<void> load() async {
    final cloud = await CloudDataGateway.instance.downloadAll();
    await replaceWithCloudData(cloud);
  }


  Map<String, dynamic> exportBackup() => {
    'payments': payments.map((e) => e.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
  };

  /// Replace finance state from Cloud without persisting business data locally.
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
    List<FinanceEntry> decode(String key, String type) {
      final result = records(key).map((raw) {
        if (raw is! Map) throw FormatException('Invalid cloud $type record');
        return FinanceEntry.fromJson(Map<String, dynamic>.from(raw));
      }).where((entry) => deletedIds[type]?.contains(entry.id) != true).toList();
      result.sort((a, b) => b.date.compareTo(a.date));
      return result;
    }
    payments = decode('payments', 'payment');
    expenses = decode('expenses', 'expense');
    _needsCloudReconciliation = false;
    _rememberCloudState();
    notifyListeners();
  }

  Future<void> mergeCloudData(Map<String, dynamic> cloud) async {
    List<FinanceEntry> merge(List<FinanceEntry> local, List<dynamic> incoming, String label) {
      final result = [...local];
      final known = local.map((entry) => entry.id).toSet();
      for (final raw in incoming) {
        if (raw is! Map) throw FormatException('Invalid cloud $label record');
        final entry = FinanceEntry.fromJson(Map<String, dynamic>.from(raw));
        if (known.add(entry.id)) result.add(entry);
      }
      result.sort((a, b) => b.date.compareTo(a.date));
      return result;
    }
    final deletedIds = <String, Set<String>>{};
    for (final raw in cloud['deletions'] as List? ?? const []) {
      if (raw is! Map) throw const FormatException('Invalid cloud deletion record');
      final item = Map<String, dynamic>.from(raw);
      final type = item['entityType']?.toString() ?? '';
      final id = item['id']?.toString() ?? '';
      if (!const {'customer', 'booking', 'walk', 'payment', 'expense'}.contains(type) || id.isEmpty) {
        throw const FormatException('Invalid cloud deletion marker');
      }
      (deletedIds[type] ??= <String>{}).add(id);
    }
    payments = merge(payments, cloud['payments'] as List, 'payment')
        .where((entry) => deletedIds['payment']?.contains(entry.id) != true).toList();
    expenses = merge(expenses, cloud['expenses'] as List, 'expense')
        .where((entry) => deletedIds['expense']?.contains(entry.id) != true).toList();
    await _save();
  }

  Future<void> restoreBackup(Map<String, dynamic> backup, {bool syncCloud = true}) async {
    final nextPayments = (backup['payments'] as List)
        .map((e) => FinanceEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final nextExpenses = (backup['expenses'] as List)
        .map((e) => FinanceEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    if (!syncCloud) {
      payments = nextPayments;
      expenses = nextExpenses;
      _needsCloudReconciliation = false;
      _rememberCloudState();
      _observedRevision = _storageRevision.value + 1;
      _storageRevision.value++;
      notifyListeners();
      return;
    }

    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final keepPayments = nextPayments.map((entry) => entry.id).toSet();
      final keepExpenses = nextExpenses.map((entry) => entry.id).toSet();
      final deletions = <Map<String, dynamic>>[
        for (final entry in payments)
          if (!keepPayments.contains(entry.id))
            {'entityType': 'payment', 'id': entry.id},
        for (final entry in expenses)
          if (!keepExpenses.contains(entry.id))
            {'entityType': 'expense', 'id': entry.id},
      ];
      try {
        await CloudDataGateway.instance.deleteCloudRecords(deletions);
        payments = nextPayments;
        expenses = nextExpenses;
        _cloudFingerprints.clear();
        await _saveUnlocked();
        if (nextPayments.isEmpty && nextExpenses.isEmpty) {
          _rememberCloudState();
          _observedRevision = _storageRevision.value + 1;
          _storageRevision.value++;
          notifyListeners();
        }
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
    });
  }

  Future<void> deletePayment(String id) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      if (!payments.any((entry) => entry.id == id)) return;
      try {
        final response = await CloudDataGateway.instance.syncBatch({
          'deletions': [{'entityType': 'payment', 'id': id}],
          'complete': true,
        });
        final accepted = response['accepted'];
        if (accepted is! Map || accepted['deletions'] != 1) {
          throw Exception('Cloud ने Payment Delete होने की पुष्टि नहीं की।');
        }
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
      payments = payments.where((entry) => entry.id != id).toList();
      _rememberCloudState();
      _observedRevision = _storageRevision.value + 1;
      _storageRevision.value++;
      notifyListeners();
    });
  }

  Future<void> deleteExpense(String id) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      if (!expenses.any((entry) => entry.id == id)) return;
      try {
        final response = await CloudDataGateway.instance.syncBatch({
          'deletions': [{'entityType': 'expense', 'id': id}],
          'complete': true,
        });
        final accepted = response['accepted'];
        if (accepted is! Map || accepted['deletions'] != 1) {
          throw Exception('Cloud ने Expense Delete होने की पुष्टि नहीं की।');
        }
      } catch (_) {
        _needsCloudReconciliation = true;
        rethrow;
      }
      expenses = expenses.where((entry) => entry.id != id).toList();
      _rememberCloudState();
      _observedRevision = _storageRevision.value + 1;
      _storageRevision.value++;
      notifyListeners();
    });
  }

  Future<void> addPayment(FinanceEntry entry) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final savedEntry = entry.withAudit(BusinessTime.now());
      payments = [savedEntry, ...payments];
      try {
        await _saveUnlocked();
      } catch (_) {
        payments = payments.where((item) => item.id != entry.id).toList();
        _needsCloudReconciliation = true;
        notifyListeners();
        rethrow;
      }
    });
  }

    Future<void> addExpense(FinanceEntry entry) async {
    await _serializeCloudWrite(() async {
      await _reconcileIfNeeded();
      final savedEntry = entry.withAudit(BusinessTime.now());
      expenses = [savedEntry, ...expenses];
      try {
        await _saveUnlocked();
      } catch (_) {
        expenses = expenses.where((item) => item.id != entry.id).toList();
        _needsCloudReconciliation = true;
        notifyListeners();
        rethrow;
      }
    });
  }

    Future<void> _reconcileIfNeeded() async {
    if (!_needsCloudReconciliation) return;
    // A timed-out write may already exist in Cloud. Refresh before accepting
    // another user-entered entry so a retry cannot silently duplicate it.
    final cloud = await CloudDataGateway.instance.downloadAll();
    await replaceWithCloudData(cloud);
  }

  void _rememberCloudState() {
    _cloudFingerprints
      ..clear()
      ..addEntries(payments.map((item) => MapEntry('payment:${item.id}', jsonEncode(item.toJson()))))
      ..addEntries(expenses.map((item) => MapEntry('expense:${item.id}', jsonEncode(item.toJson()))));
  }

  Future<void> _save() => _serializeCloudWrite(_saveUnlocked);

  Future<void> _saveUnlocked() async {
    if (!CloudDataGateway.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। Finance डेटा सेव नहीं किया गया।');
    }
    final paymentRecords = payments.map((e) => e.toJson())
      .where((record) => _cloudFingerprints['payment:${record['id']}'] != jsonEncode(record)).toList();
    final expenseRecords = expenses.map((e) => e.toJson())
      .where((record) => _cloudFingerprints['expense:${record['id']}'] != jsonEncode(record)).toList();
    final batches = <Map<String, dynamic>>[];
    for (var i = 0; i < paymentRecords.length; i += 40) {
      batches.add({'payments': paymentRecords.skip(i).take(40).toList()});
    }
    for (var i = 0; i < expenseRecords.length; i += 40) {
      batches.add({'expenses': expenseRecords.skip(i).take(40).toList()});
    }
    if (batches.isEmpty) return;
    for (var i = 0; i < batches.length; i++) {
      final batch = <String, dynamic>{
        ...batches[i],
        'complete': i == batches.length - 1,
      };
      final response = await CloudDataGateway.instance.syncBatch(batch);
      final accepted = response['accepted'];
      if (accepted is! Map) throw Exception('Cloud ने Finance डेटा सेव होने की पुष्टि नहीं की।');
      for (final type in const ['payments', 'expenses']) {
        final submitted = (batch[type] as List?)?.length ?? 0;
        if (submitted > 0 && (accepted[type] is! num || (accepted[type] as num).toInt() != submitted)) {
          throw Exception('Cloud में $type डेटा पूरा सेव नहीं हुआ।');
        }
      }
    }
    _rememberCloudState();
    _observedRevision = _storageRevision.value + 1;
    _storageRevision.value++;
    notifyListeners();
  }

  int get totalPayments => payments.fold(0, (sum, entry) => sum + entry.amount);
  int get totalExpenses => expenses.fold(0, (sum, entry) => sum + entry.amount);
}
