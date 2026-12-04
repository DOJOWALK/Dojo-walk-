import '../services/cloud_sync_service.dart';
import 'app_data.dart';
import 'finance_data.dart';

/// Application data gateway.
///
/// Screens and app lifecycle code should use this facade for coordinated
/// business-data loading, restore, sync, and status operations. Domain stores
/// remain responsible for their existing mutation rules and Cloud write queues.
class AppRepository {
  AppRepository._();

  static final AppRepository instance = AppRepository._();

  Future<Map<String, int>> loadCloudOnly(AppData appData) async {
    final financeData = FinanceData();
    try {
      return await CloudSyncService.instance.loadCloudOnly(
        appData,
        financeData,
      );
    } finally {
      financeData.dispose();
    }
  }

  Future<Map<String, int>> restoreMerge(AppData appData) async {
    return CloudSyncService.instance.restoreMerge(appData);
  }

  Future<CloudSyncSummary> syncAll(AppData appData) {
    return CloudSyncService.instance.syncAll(appData);
  }

  Future<Map<String, dynamic>> statusSnapshot(AppData appData) {
    return CloudSyncService.instance.statusSnapshot(appData);
  }
}
