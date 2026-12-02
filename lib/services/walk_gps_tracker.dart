import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../data/app_data.dart';

class WalkGpsTracker {
  WalkGpsTracker._();
  static final WalkGpsTracker instance = WalkGpsTracker._();

  StreamSubscription<Position>? _subscription;
  Future<void> _pendingPointWrites = Future<void>.value();

  /// Values: idle, starting, tracking, location_disabled, permission_denied,
  /// permission_denied_forever, stream_error, save_error, start_error.
  final ValueNotifier<String> status = ValueNotifier<String>('idle');

  bool get isTracking => _subscription != null;

  void _queuePoint(AppData data, Position position) {
    _pendingPointWrites = _pendingPointWrites.then((_) async {
      await data.addGpsPoint(
        position.latitude,
        position.longitude,
        position.accuracy,
      );
    }).catchError((Object error) {
      debugPrint('Unable to save walk GPS point: $error');
      status.value = 'save_error';
    });
  }

  Future<bool> start(AppData data, {bool requestPermission = true}) async {
    if (_subscription != null) {
      return true;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        status.value = 'location_disabled';
        return false;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        status.value = 'permission_denied';
        return false;
      }
      if (permission == LocationPermission.deniedForever) {
        status.value = 'permission_denied_forever';
        return false;
      }

      final settings = AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 5,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'DOJO WALK • Live Walk',
          notificationText: 'GPS route tracking is active. Tap to return to your walk.',
          notificationChannelName: 'Live walk location',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
      status.value = 'starting';
      _subscription = Geolocator.getPositionStream(locationSettings: settings).listen(
        (position) {
          if (position.accuracy <= 50) {
            status.value = 'tracking';
            _queuePoint(data, position);
          }
        },
        onError: (Object error) {
          debugPrint('Walk GPS error: $error');
          status.value = 'stream_error';
          final failedSubscription = _subscription;
          _subscription = null;
          unawaited(failedSubscription?.cancel());
        },
        cancelOnError: true,
      );
      return true;
    } catch (error) {
      debugPrint('Unable to start walk GPS: $error');
      _subscription = null;
      status.value = 'start_error';
      return false;
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    await _pendingPointWrites;
    status.value = 'idle';
  }

  void dispose() {
    unawaited(stop());
    status.dispose();
  }
}
