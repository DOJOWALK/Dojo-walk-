import 'dart:convert';
import 'dart:math';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// API URL is injected at build time; never hard-code secrets or credentials.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _apiBase = String.fromEnvironment('DOJO_API_URL');
  static const _tokenKey = 'dojo_auth_session_token';
  static const _deviceKey = 'dojo_auth_device_id';

  String get _baseUrl => _apiBase.replaceFirst(RegExp(r'/+
  Future<String> _deviceId() async {
    var id = await _storage.read(key: _deviceKey);
    if (id != null && id.length >= 24) return id;
    final random = Random.secure();
    id = List.generate(32, (_) => random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
    await _storage.write(key: _deviceKey, value: id);
    return id;
  }

  Future<String> _deviceName() async {
    final info = DeviceInfoPlugin();
    final android = await info.androidInfo;
    return '${android.manufacturer} ${android.model}'.trim();
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    if (!isConfigured) throw Exception('सुरक्षित सर्वर अभी कनेक्ट नहीं है।');
    final response = await http.post(
      Uri.parse('$_baseUrl/v1/auth/login'),
      headers: {'content-type':'application/json'},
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

  Future<bool> hasValidSession() async {
    if (!isConfigured) return false;
    final token = await _storage.read(key: _tokenKey);
    if (token == null) return false;
    try {
      final response = await http.get(Uri.parse('$_baseUrl/v1/auth/me'),
        headers: {'authorization':'Bearer $token'}).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return true;
      if (response.statusCode == 401 || response.statusCode == 403) {
        await _storage.delete(key: _tokenKey);
        return false;
      }
      // Keep the local session token during temporary network/server outages.
      // Cloud API requests still require server-side validation.
      return true;
    } catch (_) {
      // Offline mode must not lock the user out of locally stored walk records.
      return true;
    }
    
  }

  Future<void> logout() async {
    final token = await _storage.read(key: _tokenKey);
    if (token != null && isConfigured) {
      try {
        await http.post(Uri.parse('$_baseUrl/v1/auth/logout'),
          headers: {'authorization':'Bearer $token'}).timeout(const Duration(seconds: 15));
      } catch (_) {}
    }
    await _storage.delete(key: _tokenKey);
  }

  Future<String?> sessionToken() => _storage.read(key: _tokenKey);
}
), '');
  bool get isConfigured => _baseUrl.startsWith('https://');
  Future<String> _deviceId() async {
    var id = await _storage.read(key: _deviceKey);
    if (id != null && id.length >= 24) return id;
    final random = Random.secure();
    id = List.generate(32, (_) => random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
    await _storage.write(key: _deviceKey, value: id);
    return id;
  }

  Future<String> _deviceName() async {
    final info = DeviceInfoPlugin();
    final android = await info.androidInfo;
    return '${android.manufacturer} ${android.model}'.trim();
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    if (!isConfigured) throw Exception('सुरक्षित सर्वर अभी कनेक्ट नहीं है।');
    final response = await http.post(
      Uri.parse('$_apiBase/v1/auth/login'),
      headers: {'content-type':'application/json'},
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

  Future<bool> hasValidSession() async {
    if (!isConfigured) return false;
    final token = await _storage.read(key: _tokenKey);
    if (token == null) return false;
    try {
      final response = await http.get(Uri.parse('$_apiBase/v1/auth/me'),
        headers: {'authorization':'Bearer $token'}).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return true;
    } catch (_) {}
    await _storage.delete(key: _tokenKey);
    return false;
  }

  Future<void> logout() async {
    final token = await _storage.read(key: _tokenKey);
    if (token != null && isConfigured) {
      try {
        await http.post(Uri.parse('$_apiBase/v1/auth/logout'),
          headers: {'authorization':'Bearer $token'}).timeout(const Duration(seconds: 15));
      } catch (_) {}
    }
    await _storage.delete(key: _tokenKey);
  }

  Future<String?> sessionToken() => _storage.read(key: _tokenKey);
}
