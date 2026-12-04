import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// DOJO WALK business timestamps always use India Standard Time.
abstract final class BusinessTime {
  static const String timeZoneId = 'Asia/Kolkata';
  static bool _initialized = false;

  static void initialize() {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(timeZoneId));
    _initialized = true;
  }

  static tz.Location get location {
    initialize();
    return tz.getLocation(timeZoneId);
  }

  /// Current wall-clock time in the business timezone.
  static tz.TZDateTime now() => tz.TZDateTime.now(location);

  /// Construct a business-local date/time without relying on device timezone.
  static tz.TZDateTime at(
    int year, [int month = 1, int day = 1, int hour = 0,
    int minute = 0, int second = 0, int millisecond = 0,
    int microsecond = 0]
  ) => tz.TZDateTime(
    location, year, month, day, hour, minute, second, millisecond, microsecond,
  );

  static tz.TZDateTime startOfDay(DateTime value) =>
      at(value.year, value.month, value.day);

  static tz.TZDateTime startOfMonth(DateTime value) =>
      at(value.year, value.month);

  static tz.TZDateTime startOfNextMonth(DateTime value) =>
      at(value.year, value.month + 1);

  static bool isSameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  static bool isSameMonth(DateTime first, DateTime second) =>
      first.year == second.year && first.month == second.month;

  /// Parse timestamps as instants, but interpret legacy offset-free values as
  /// India-local wall time so records remain stable on devices in other zones.
  static tz.TZDateTime parse(String value) {
    initialize();
    final hasOffset = RegExp(r'(Z|[+-]\d{2}:?\d{2})$',
      caseSensitive: false).hasMatch(value.trim());
    final parsed = DateTime.parse(value);
    if (hasOffset) return tz.TZDateTime.from(parsed, location);
    return at(parsed.year, parsed.month, parsed.day, parsed.hour,
      parsed.minute, parsed.second, parsed.millisecond, parsed.microsecond);
  }

  static tz.TZDateTime? tryParse(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      return parse(value);
    } catch (_) {
      return null;
    }
  }

  static String _serializeWithOffset(tz.TZDateTime value) {
    final utcFields = DateTime.utc(
      value.year, value.month, value.day, value.hour, value.minute,
      value.second, value.millisecond, value.microsecond,
    ).toIso8601String();
    final base = utcFields.substring(0, utcFields.length - 1);
    final offsetMinutes = value.timeZoneOffset.inMinutes;
    final sign = offsetMinutes < 0 ? '-' : '+';
    final absoluteMinutes = offsetMinutes.abs();
    final hours = (absoluteMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (absoluteMinutes % 60).toString().padLeft(2, '0');
    return '$base$sign$hours:$minutes';
  }

  /// Serialize a user-selected calendar date/time as IST wall-clock time.
  static String serializeWall(DateTime value) => _serializeWithOffset(at(
    value.year, value.month, value.day, value.hour, value.minute,
    value.second, value.millisecond, value.microsecond,
  ));

  /// Serialize an actual event timestamp while preserving its instant.
  static String serialize(DateTime value) =>
      _serializeWithOffset(tz.TZDateTime.from(value, location));
}
