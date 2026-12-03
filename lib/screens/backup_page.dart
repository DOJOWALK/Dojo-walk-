import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';
import '../data/finance_data.dart';
import '../services/walk_gps_tracker.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.data});
  final AppData data;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final finance = FinanceData();
  bool busy = false;
  late final Future<void> financeReady;

  @override
  void initState() {
    super.initState();
    financeReady = finance.load();
  }

  @override
  void dispose() {
    finance.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() => busy = true);
    try {
      await financeReady;
      final backup = {
        'app': 'DOJO WALK',
        'schemaVersion': 1,
        'createdAt': DateTime.now().toIso8601String(),
        'appData': widget.data.exportBackup(),
        'financeData': finance.exportBackup(),
      };
      final bytes = Uint8List.fromList(utf8.encode(
        const JsonEncoder.withIndent('  ').convert(backup),
      ));
      await Share.shareXFiles([
        XFile.fromData(bytes, mimeType: 'application/json',
            name: 'DOJO-WALK-backup.json'),
      ], subject: 'DOJO WALK backup');
    } catch (e) {
      _message('Backup export failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _restore() async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(hi ? 'बैकअप रीस्टोर करें?' : 'Restore backup?'),
        content: Text(hi
            ? 'रीस्टोर करने पर मौजूदा ग्राहक, वॉक, पेमेंट और खर्च डेटा बैकअप से बदल जाएगा। Cloud में बैकअप में शामिल न होने वाले रिकॉर्ड भी हट जाएँगे। पहले मौजूदा डेटा का बैकअप लें।'
            : 'Restoring replaces the current customers, walks, payments and expenses. Cloud records not included in the selected backup will also be deleted. Export a backup of current data first.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true),
              child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => busy = true);
    try {
      await financeReady;
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null) return;
      final bytes = result.files.single.bytes;
      if (bytes == null) throw const FormatException('Could not read selected file');
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic> ||
          !['DOJO WALK', 'Walk Manager Pro'].contains(decoded['app']) ||
          decoded['schemaVersion'] != 1 ||
          decoded['appData'] is! Map ||
          decoded['financeData'] is! Map) {
        throw const FormatException('This is not a supported DOJO WALK backup');
      }
      final appBackup = Map<String, dynamic>.from(decoded['appData'] as Map);
      final financeBackup = Map<String, dynamic>.from(decoded['financeData'] as Map);

      // Decode every record before touching local storage. A malformed item must
      // never leave the app with only part of a backup applied.
      void validateRecords(
        dynamic raw,
        String label,
        String Function(Map<String, dynamic>) decodeId,
        void Function(Map<String, dynamic>) decode,
      ) {
        if (raw is! List) throw FormatException('Backup $label list is missing');
        final ids = <String>{};
        for (final item in raw) {
          if (item is! Map) throw FormatException('Invalid $label record');
          final json = Map<String, dynamic>.from(item);
          final id = decodeId(json);
          if (id.trim().isEmpty || !ids.add(id)) {
            throw FormatException('Backup contains an empty or duplicate $label ID');
          }
          decode(json);
        }
      }

      validateRecords(appBackup['customers'], 'customer',
          (json) => (json['id'] as String?) ?? '',
          (json) => WalkCustomer.fromJson(json));
      validateRecords(appBackup['walks'], 'walk',
          (json) => (json['id'] as String?) ?? '',
          (json) => WalkRecord.fromJson(json));
      validateRecords(appBackup['bookings'] ?? const [], 'booking',
          (json) => (json['id'] as String?) ?? '',
          (json) => WalkBooking.fromJson(json));
      final active = appBackup['activeWalk'];
      if (active != null) {
        if (active is! Map) throw const FormatException('Invalid active walk');
        WalkRecord.fromJson(Map<String, dynamic>.from(active));
      }
      validateRecords(financeBackup['payments'], 'payment',
          (json) => (json['id'] as String?) ?? '',
          (json) => FinanceEntry.fromJson(json));
      validateRecords(financeBackup['expenses'], 'expense',
          (json) => (json['id'] as String?) ?? '',
          (json) => FinanceEntry.fromJson(json));

      final previousApp = widget.data.exportBackup();
      final previousFinance = finance.exportBackup();
      await WalkGpsTracker.instance.stop();
      try {
        await widget.data.restoreBackup(appBackup);
        await finance.restoreBackup(financeBackup);
      } catch (restoreError) {
        // Roll both stores back if either persistence step fails.
        try {
          await widget.data.restoreBackup(previousApp);
          await finance.restoreBackup(previousFinance);
        } catch (rollbackError) {
          throw Exception('Restore failed ($restoreError); rollback also failed ($rollbackError).');
        }
        // stop() ran before restore. If rollback restores an active walk,
        // resume its GPS tracker before reporting the failed restore.
        if (widget.data.activeWalk != null) {
          try {
            await WalkGpsTracker.instance.start(widget.data, requestPermission: false);
          } catch (gpsError) {
            throw Exception('Restore failed ($restoreError). Previous data was restored, but GPS tracking could not restart: $gpsError');
          }
        }
        rethrow;
      }
      if (widget.data.activeWalk != null) {
        await WalkGpsTracker.instance.start(widget.data, requestPermission: false);
      }
      if (mounted) _message(hi ? 'बैकअप सफलतापूर्वक रीस्टोर हुआ।' : 'Backup restored successfully.');
    } catch (e) {
      _message((hi ? 'रीस्टोर नहीं हुआ: ' : 'Restore failed: ') + e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'बैकअप और रीस्टोर' : 'Backup & Restore')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.cloud_upload_outlined, size: 38, color: Color(0xFF475569)),
                const SizedBox(height: 12),
                Text(hi ? 'अपने डेटा की सुरक्षित कॉपी रखें' : 'Keep a safe copy of your data',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(hi
                    ? 'बैकअप में ग्राहक, शेड्यूल से जुड़ी वॉक हिस्ट्री, सक्रिय वॉक, पेमेंट और खर्च शामिल हैं।'
                    : 'The backup includes customers, walk history, active walk, payments and expenses.'),
                const SizedBox(height: 8),
                Text(hi
                    ? 'बैकअप JSON फाइल के रूप में शेयर होगी। इसे सुरक्षित जगह पर सेव रखें।'
                    : 'The backup is shared as a JSON file. Store it somewhere safe.'),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : _export,
            icon: const Icon(Icons.save_alt),
            label: Text(hi ? 'बैकअप एक्सपोर्ट करें' : 'Export backup'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: busy ? null : _restore,
            icon: const Icon(Icons.restore),
            label: Text(hi ? 'JSON बैकअप रीस्टोर करें' : 'Restore JSON backup'),
          ),
          if (busy) const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
          const SizedBox(height: 16),
          Text(hi
              ? 'ध्यान दें: रीस्टोर करने से मौजूदा डेटा बदल जाता है। बैकअप फाइल किसी भरोसेमंद और सुरक्षित जगह रखें।'
              : 'Important: Restore replaces existing app data. Keep backup files in a trusted, secure location.',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
