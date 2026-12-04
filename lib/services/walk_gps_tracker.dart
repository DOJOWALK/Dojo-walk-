import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../data/app_data.dart';

class WalkGpsTracker {
  WalkGpsTracker._();
  static final WalkGpsTracker instance = WalkGpsTracker._();

  StreamSubscription<Position>? _subscription;
  final List<Position> _pendingPositions = <Position>[];
  AppData? _appData;
  Future<void>? _flushFuture;
  Position? _lastAcceptedPosition;

  // Navigation-grade filtering: reject weak fixes and implausible jumps while
  // retaining genuine walking turns and route geometry.
  bool _acceptPosition(Position position) {
    final accuracy = position.accuracy;
    if (!accuracy.isFinite || accuracy < 0 || accuracy > 25) return false;
    final previous = _lastAcceptedPosition;
    if (previous != null) {
      final elapsed = position.timestamp.difference(previous.timestamp).inMilliseconds / 1000;
      if (elapsed <= 0) return false;
      final meters = Geolocator.distanceBetween(
        previous.latitude, previous.longitude,
        position.latitude, position.longitude,
      );
      final allowedMeters = (elapsed * 4.0 + (accuracy + previous.accuracy) * 1.5)
          .clamp(25.0, 65.0);
      if (!meters.isFinite || meters > allowedMeters) return false;
    }
    _lastAcceptedPosition = position;
    return true;
  }

  /// Values: idle, starting, tracking, location_disabled, permission_denied,
  /// permission_denied_forever, stream_error, save_error, start_error.
  final ValueNotifier<String> status = ValueNotifier<String>('idle');

  bool get isTracking => _subscription != null;

  void _queuePoint(AppData data, Position position) {
    _pendingPositions.add(position);
    unawaited(_flushPendingPoints(data).catchError((Object error) {
      debugPrint('Unable to save walk GPS point: $error');
      status.value = 'save_error';
    }));
  }

  Future<void> _flushPendingPoints(AppData data) {
    // Concurrent callers (especially Stop) must await the same in-flight
    // Cloud write instead of returning early while points are still pending.
    final active = _flushFuture;
    if (active != null) {
      // A GPS callback can enqueue a point after the active drain has observed
      // an empty queue but just before its Future completes. Re-check after
      // that drain so the newly queued point is not left waiting indefinitely.
      return active.then<void>((_) async {
        if (_pendingPositions.isNotEmpty) {
          await _flushPendingPoints(data);
        }
      });
    }

    late final Future<void> run;
    run = _drainPendingPoints(data).whenComplete(() {
      if (identical(_flushFuture, run)) _flushFuture = null;
    });
    _flushFuture = run;
    return run;
  }

  Future<void> _drainPendingPoints(AppData data) async {
    while (_pendingPositions.isNotEmpty) {
      final point = _pendingPositions.first;
      await data.addGpsPoint(point.latitude, point.longitude, point.accuracy, recordedAt: point.timestamp);
      _pendingPositions.removeAt(0);
    }
    if (_subscription != null) status.value = 'tracking';
  }

  Future<bool> start(AppData data, {bool requestPermission = true}) async {
    _appData = data;
    if (_subscription != null) {
      return true;
    }
    _lastAcceptedPosition = null;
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
          if (_acceptPosition(position)) {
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
    final data = _appData;
    if (data != null && _pendingPositions.isNotEmpty) {
      await _flushPendingPoints(data);
    }
    if (_pendingPositions.isNotEmpty) {
      status.value = 'save_error';
      throw StateError('Some GPS route points are still not saved to Cloud.');
    }
    status.value = 'idle';
  }

  void dispose() {
    unawaited(stop());
    status.dispose();
  }
}
