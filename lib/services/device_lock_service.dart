import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceLockService {
  DeviceLockService._();
  static const _key = 'dojo_walk_device_lock_enabled_v1';
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  static Future<bool> load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_key) ?? false;
    enabled.value = value;
    return value;
  }

  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
    enabled.value = value;
  }
}
