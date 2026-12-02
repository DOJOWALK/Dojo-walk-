import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class FinanceEntry {
  const FinanceEntry({required this.id, required this.title, required this.amount, required this.date, this.note = '', this.customerId, this.bookingId, this.paymentMethod = 'cash', this.paymentStatus = 'advance'});
  final String id;
  final String title;
  final int amount;
  final DateTime date;
  final String note;
  final String? customerId, bookingId;
  final String paymentMethod;
  final String paymentStatus;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'amount': amount, 'date': date.toIso8601String(), 'note': note, 'customerId': customerId, 'bookingId': bookingId, 'paymentMethod': paymentMethod, 'paymentStatus': paymentStatus};
  factory FinanceEntry.fromJson(Map<String, dynamic> json) => FinanceEntry(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    amount: (json['amount'] as num?)?.toInt() ?? 0,
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    note: json['note'] as String? ?? '',
    customerId: json['customerId'] as String?,
    bookingId: json['bookingId'] as String?,
    paymentMethod: json['paymentMethod'] as String? ?? 'cash',
    paymentStatus: json['paymentStatus'] as String? ?? 'advance',
  );
}

class FinanceData extends ChangeNotifier {
  static final ValueNotifier<int> _storageRevision = ValueNotifier<int>(0);
  late int _observedRevision;

  FinanceData() {
    _observedRevision = _storageRevision.value;
    _storageRevision.addListener(_handleExternalSave);
  }

  void _handleExternalSave() {
    if (_storageRevision.value == _observedRevision) return;
    _observedRevision = _storageRevision.value;
    load();
  }

  @override
  void dispose() {
    _storageRevision.removeListener(_handleExternalSave);
    super.dispose();
  }

  static const _paymentsKey = 'wmp_payments_v1';
  static const _expensesKey = 'wmp_expenses_v1';
  List<FinanceEntry> payments = [];
  List<FinanceEntry> expenses = [];
  Future<void> _saveQueue = Future<void>.value();

  Future<void> load() async {
    // Wait for local writes before reading, so a refresh cannot replace newer
    // in-memory finance entries with an older SharedPreferences snapshot.
    await _saveQueue;
    final prefs = await SharedPreferences.getInstance();
    payments = _decode(prefs.getString(_paymentsKey));
    expenses = _decode(prefs.getString(_expensesKey));
    _observedRevision = _storageRevision.value;
    notifyListeners();
  }

  List<FinanceEntry> _decode(String? raw) {
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((item) => FinanceEntry.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
    } catch (_) {
      return [];
    }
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

  Future<void> restoreBackup(Map<String, dynamic> backup) async {
    final nextPayments = (backup['payments'] as List)
        .map((e) => FinanceEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final nextExpenses = (backup['expenses'] as List)
        .map((e) => FinanceEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    payments = nextPayments;
    expenses = nextExpenses;
    await _save();
  }

  Future<void> addPayment(FinanceEntry entry) async {
    payments = [entry, ...payments];
    await _save();
  }

  Future<void> addExpense(FinanceEntry entry) async {
    expenses = [entry, ...expenses];
    await _save();
  }

  Future<void> _save() {
    // Serialize payment/expense writes just like AppData writes. This avoids
    // overlapping SharedPreferences writes when multiple entries are saved.
    _saveQueue = _saveQueue
        .catchError((Object error) {
          debugPrint('Previous finance-data save failed: $error');
        })
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_paymentsKey,
              jsonEncode(payments.map((e) => e.toJson()).toList()));
          await prefs.setString(_expensesKey,
              jsonEncode(expenses.map((e) => e.toJson()).toList()));
          _observedRevision = _storageRevision.value + 1;
          _storageRevision.value++;
          notifyListeners();
        });
    return _saveQueue;
  }

  int get totalPayments => payments.fold(0, (sum, entry) => sum + entry.amount);
  int get totalExpenses => expenses.fold(0, (sum, entry) => sum + entry.amount);
}
