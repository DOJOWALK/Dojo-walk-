import 'auth_service.dart';

/// The single transport boundary between business data and the Cloud API.
/// Domain stores use this gateway instead of depending on AuthService directly.
class CloudDataGateway {
  CloudDataGateway._();

  static final CloudDataGateway instance = CloudDataGateway._();

  bool get isConfigured => AuthService.instance.isConfigured;

  Future<Map<String, dynamic>> downloadAll() =>
      AuthService.instance.downloadAll();

  Future<Map<String, dynamic>> syncBatch(Map<String, dynamic> payload) =>
      AuthService.instance.syncBatch(payload);

  Future<void> deleteCloudRecords(List<Map<String, dynamic>> deletions) =>
      AuthService.instance.deleteCloudRecords(deletions);

  Future<Map<String, dynamic>> syncStatus() =>
      AuthService.instance.syncStatus();
}
