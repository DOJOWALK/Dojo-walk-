import 'dart:convert';
import 'dart:math';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// API URL is injected at build time; never hard-code secrets or credentials.
enum AuthSessionStatus { authenticated, unauthenticated, expired, replaced, noInternet, unavailable }

class NoInternetException implements Exception {
  const NoInternetException();
}

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _apiBase = String.fromEnvironment('DOJO_API_URL');
  static const _tokenKey = 'dojo_auth_session_token';
  static const _pendingLogoutTokenKey = 'dojo_pending_logout_token';
  static const _deviceKey = 'dojo_auth_device_id';

  String get _baseUrl => _apiBase.replaceFirst(RegExp(r'/+$'), '');
  bool get isConfigured => _baseUrl.startsWith('https://');

  /// Uses a lightweight public connectivity endpoint to distinguish an
  /// offline device from a DOJO WALK Cloud API outage.
  static Future<bool> hasInternetAccess() async {
    try {
      final response = await http.get(
        Uri.parse('https://connectivitycheck.gstatic.com/generate_204'),
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  Future<String> _deviceId() async {
    var id = await _storage.read(key: _deviceKey);
    if (id != null && id.length >= 24) return id;
    final random = Random.secure();
    id = List.generate(32, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    await _storage.write(key: _deviceKey, value: id);
    return id;
  }

  Future<String> _deviceName() async {
    final info = DeviceInfoPlugin();
    final android = await info.androidInfo;
    return '${android.manufacturer} ${android.model}'.trim();
  }

  Future<String> _requireToken() async {
    if (!isConfigured) throw Exception('सुरक्षित सर्वर अभी कनेक्ट नहीं है।');
    final token = await _storage.read(key: _tokenKey);
    if (token == null) throw Exception('कृपया पहले Login करें।');
    return token;
  }

  Map<String, String> _headers(String token) => {
    'authorization': 'Bearer $token',
    'content-type': 'application/json',
  };

  Future<Map<String, dynamic>> login(String email, String password) async {
    await _flushPendingLogout();
    if (!isConfigured) throw Exception('सुरक्षित सर्वर अभी कनेक्ट नहीं है।');
    final response = await http.post(
      Uri.parse('$_baseUrl/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
        'deviceId': await _deviceId(),
        'deviceName': await _deviceName(),
      }),
    ).timeout(const Duration(seconds: 20));
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'Login असफल हुआ।');
    }
    final token = body['token'];
    if (token is! String || token.length < 30) throw Exception('सर्वर ने अमान्य Session दिया।');
    await _storage.write(key: _tokenKey, value: token);
    return body;
  }

  Future<AuthSessionStatus> checkSession() async {
    if (!isConfigured) return AuthSessionStatus.unavailable;
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      await _flushPendingLogout();
      return AuthSessionStatus.unauthenticated;
    }
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/v1/auth/me'),
        headers: _headers(token),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return AuthSessionStatus.authenticated;
      if (response.statusCode == 401 || response.statusCode == 403) {
        Map<String, dynamic> body = {};
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) body = decoded;
        } catch (_) {}
        if (body['code'] == 'SESSION_REPLACED') {
          return AuthSessionStatus.replaced;
        }
        await _storage.delete(key: _tokenKey);
        return AuthSessionStatus.expired;
      }
      // Receiving an HTTP response proves internet access; the Cloud API failed.
      return AuthSessionStatus.unavailable;
    } catch (_) {
      // Preserve the token during outages; only 401/403 above clears it.
      return await hasInternetAccess()
          ? AuthSessionStatus.unavailable
          : AuthSessionStatus.noInternet;
    }
  }

  Future<bool> hasValidSession() async =>
      await checkSession() == AuthSessionStatus.authenticated;

  Future<List<Map<String, dynamic>>> devices() async {
    final token = await _requireToken();
    final response = await http.get(
      Uri.parse('$_baseUrl/v1/auth/devices'),
      headers: _headers(token),
    ).timeout(const Duration(seconds: 20));
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'डिवाइस सूची नहीं मिल सकी।');
    }
    final items = body['devices'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> revokeDevice(String deviceId) async {
    final token = await _requireToken();
    final response = await http.post(
      Uri.parse('$_baseUrl/v1/auth/revoke-device'),
      headers: _headers(token),
      body: jsonEncode({'deviceId': deviceId}),
    ).timeout(const Duration(seconds: 20));
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'डिवाइस हटाया नहीं जा सका।');
    }
  }

  Future<Map<String, dynamic>> syncStatus() async {
    final token = await _requireToken();
    final response = await http.get(
      Uri.parse('$_baseUrl/v1/sync/status'),
      headers: _headers(token),
    ).timeout(const Duration(seconds: 20));
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Cloud Status का जवाब सही नहीं है।');
    }
    if (response.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'Cloud Status नहीं मिल सका।');
    }
    return body;
  }

  Future<Map<String, dynamic>> syncBatch(Map<String, dynamic> payload) async {
    final token = await _requireToken();
    final response = await http.post(
      Uri.parse('$_baseUrl/v1/sync'),
      headers: _headers(token),
      body: jsonEncode(payload),
    ).timeout(const Duration(seconds: 45));
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('सर्वर से सही Sync जवाब नहीं मिला।');
    }
    if (response.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'Cloud Sync असफल हुआ।');
    }
    return body;
  }

  /// Delete records from the authenticated account in bounded, acknowledged batches.
  /// Used by full JSON backup restore so records omitted from a replacement backup
  /// do not reappear on the next Cloud download.
  Future<void> deleteCloudRecords(List<Map<String, dynamic>> deletions) async {
    for (var offset = 0; offset < deletions.length; offset += 500) {
      final batch = deletions.skip(offset).take(500).toList();
      final response = await syncBatch({
        'deletions': batch,
        'complete': offset + batch.length >= deletions.length,
      });
      final accepted = response['accepted'];
      if (accepted is! Map || accepted['deletions'] != batch.length) {
        throw Exception('Cloud ने सभी हटाए जाने वाले रिकॉर्ड की पुष्टि नहीं की।');
      }
    }
  }

  Future<Map<String, dynamic>> downloadAll() async {
    final token = await _requireToken();
    final customers = <dynamic>[];
    final bookings = <dynamic>[];
    final walks = <dynamic>[];
    final payments = <dynamic>[];
    final expenses = <dynamic>[];
    final routePoints = <dynamic>[];
    final deletions = <dynamic>[];
    Map<String, dynamic>? cursor;
    var pages = 0;
    do {
      final uri = Uri.parse('$_baseUrl/v1/sync/download').replace(
        queryParameters: cursor == null
            ? null
            : cursor.map((key, value) => MapEntry(key, value.toString())),
      );
      final response = await http.get(uri, headers: _headers(token))
          .timeout(const Duration(seconds: 60));
      Map<String, dynamic> body;
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        throw Exception('Cloud Restore का जवाब सही नहीं है।');
      }
      if (response.statusCode != 200 || body['ok'] != true) {
        throw Exception(body['error'] ?? 'Cloud से डेटा डाउनलोड नहीं हुआ।');
      }
      for (final entry in <String, List<dynamic>>{
        'customers': customers,
        'bookings': bookings,
        'walks': walks,
        'payments': payments,
        'expenses': expenses,
        'routePoints': routePoints,
        'deletions': deletions,
      }.entries) {
        if (body[entry.key] is! List) {
          throw Exception('Cloud Restore में ${entry.key} डेटा अधूरा है।');
        }
        entry.value.addAll(body[entry.key] as List);
      }
      final next = body['nextCursor'];
      if (next == null) {
        cursor = null;
      } else if (next is Map) {
        cursor = Map<String, dynamic>.from(next);
      } else {
        throw Exception('Cloud Restore का pagination cursor अमान्य है।');
      }
      pages++;
      if (pages > 10000) {
        throw Exception('Cloud Restore में बहुत अधिक pages हैं।');
      }
    } while (cursor != null);

    final walksById = <String, Map<String, dynamic>>{};
    for (final raw in walks) {
      if (raw is! Map) throw Exception('Cloud Restore में walk रिकॉर्ड अमान्य है।');
      final walk = Map<String, dynamic>.from(raw);
      walk['route'] = <Map<String, dynamic>>[];
      walksById[walk['id'].toString()] = walk;
    }
    routePoints.sort((a, b) {
      final left = Map<String, dynamic>.from(a as Map);
      final right = Map<String, dynamic>.from(b as Map);
      final byWalk = left['walkId'].toString().compareTo(right['walkId'].toString());
      return byWalk != 0
          ? byWalk
          : (left['pointIndex'] as num).compareTo(right['pointIndex'] as num);
    });
    for (final raw in routePoints) {
      if (raw is! Map) throw Exception('Cloud GPS पॉइंट अमान्य है।');
      final point = Map<String, dynamic>.from(raw);
      final walk = walksById[point['walkId'].toString()];
      if (walk == null) continue;
      (walk['route'] as List).add({
        'lat': (point['lat'] as num).toDouble(),
        'lon': (point['lon'] as num).toDouble(),
        if (point['accuracy'] is num)
          'accuracy': (point['accuracy'] as num).toDouble(),
        if (point['recordedAt'] is String)
          'recordedAt': point['recordedAt'],
      });
    }
    return {
      'ok': true,
      'customers': customers,
      'bookings': bookings,
      'walks': walksById.values.toList(),
      'payments': payments,
      'expenses': expenses,
      'deletions': deletions,
    };
  }

  Future<void> _flushPendingLogout() async {
    if (!isConfigured) return;
    final token = await _storage.read(key: _pendingLogoutTokenKey);
    if (token == null) return;
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/v1/auth/logout'),
        headers: _headers(token),
      ).timeout(const Duration(seconds: 15));
      // A 401/403 means this session is already unusable; a 200 must confirm
      // the Worker actually revoked it before the pending token is discarded.
      var revoked = response.statusCode == 401 || response.statusCode == 403;
      if (response.statusCode == 200) {
        try {
          final body = jsonDecode(response.body);
          revoked = body is Map && body['ok'] == true;
        } catch (_) {}
      }
      if (revoked) await _storage.delete(key: _pendingLogoutTokenKey);
    } catch (_) {
      // Keep the encrypted token and retry revocation on the next launch/login.
    }
  }

  Future<void> clearLocalSession() async {
    await _storage.delete(key: _tokenKey);
  }

  Future<void> logout() async {
    final token = await _storage.read(key: _tokenKey);
    if (token != null) {
      // Persist a revocation retry before clearing the active login token. This
      // keeps explicit local logout immediate even when the device is offline.
      await _storage.write(key: _pendingLogoutTokenKey, value: token);
      await _flushPendingLogout();
    }
    await _storage.delete(key: _tokenKey);
  }

  /// Authenticated JSON GET for owner-only domain APIs.
  Future<Map<String, dynamic>> getAuthenticatedJson(String path) async {
    if (!path.startsWith('/') || path.startsWith('//')) {
      throw ArgumentError('API path must be relative to the configured Worker.');
    }
    final token = await _requireToken();
    final response = await http.get(
      Uri.parse('$_baseUrl$path'),
      headers: _headers(token),
    ).timeout(const Duration(seconds: 25));
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Cloud से सही जवाब नहीं मिला।');
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'Cloud request असफल हुआ।');
    }
    return body;
  }

  /// Authenticated JSON POST for owner-only domain APIs.
  Future<Map<String, dynamic>> postAuthenticatedJson(
    String path,
    Map<String, dynamic> payload,
  ) async {
    if (!path.startsWith('/') || path.startsWith('//')) {
      throw ArgumentError('API path must be relative to the configured Worker.');
    }
    final token = await _requireToken();
    final response = await http.post(
      Uri.parse('$_baseUrl$path'),
      headers: _headers(token),
      body: jsonEncode(payload),
    ).timeout(const Duration(seconds: 30));
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Cloud से सही जवाब नहीं मिला।');
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'Cloud request असफल हुआ।');
    }
    return body;
  }

  Future<Map<String, dynamic>> ownerProfile() async =>
      (await getAuthenticatedJson('/v1/auth/profile'))['profile'] as Map<String, dynamic>;

  Future<Map<String, dynamic>> updateOwnerProfile({
    required String ownerName,
    required String phone,
    required String email,
    required String currentPassword,
  }) async =>
      (await postAuthenticatedJson('/v1/auth/profile', {
        'ownerName': ownerName.trim(),
        'phone': phone.trim(),
        'email': email.trim(),
        'currentPassword': currentPassword,
      }))['profile'] as Map<String, dynamic>;

  Future<void> changeAccountPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await postAuthenticatedJson('/v1/auth/change-password', {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<String?> sessionToken() => _storage.read(key: _tokenKey);
}
