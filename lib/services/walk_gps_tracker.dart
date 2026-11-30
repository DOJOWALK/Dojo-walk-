import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../data/app_data.dart';

class WalkGpsTracker {
  WalkGpsTracker._();
  static final WalkGpsTracker instance = WalkGpsTracker._();
  StreamSubscription<Position>? _subscription;
  bool get isTracking => _subscription != null;

  Future<bool> start(AppData data, {bool requestPermission = true}) async {
    if (_subscription != null) return true;
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && requestPermission) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) return false;

    final settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 5,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Walk Manager Pro • Live walk',
        notificationText: 'GPS route tracking is active. Tap to return to your walk.',
        notificationChannelName: 'Live walk location',
        enableWakeLock: true,
        setOngoing: true,
      ),
    );
    try {
      _subscription = Geolocator.getPositionStream(locationSettings: settings).listen(
        (position) {
          if (position.accuracy <= 50) {
            data.addGpsPoint(position.latitude, position.longitude, position.accuracy);
          }
        },
        onError: (Object error) {
          debugPrint('Walk GPS error: $error');
        },
      );
      return true;
    } catch (error) {
      debugPrint('Unable to start walk GPS: $error');
      _subscription = null;
      return false;
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
