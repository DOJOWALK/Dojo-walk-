/// Shared schedule-time selection rules for customers and bookings.
abstract final class ScheduleEngine {
  /// Returns the configured walk times for [day], including Sunday overrides.
  ///
  /// Custom times are split into morning/evening halves on Sundays. When an
  /// evening-only Sunday has no evening custom time, the final custom time is
  /// retained as the fallback, matching the legacy schedule behavior.
  static List<String> scheduleTimesFor({
    required DateTime day,
    required List<String> customTimes,
    required String sundaySession,
    required String walkSession,
    required String time,
    required String eveningTime,
  }) {
    final isSundayOverride =
        day.weekday == DateTime.sunday && sundaySession != 'off';

    if (customTimes.isNotEmpty) {
      if (!isSundayOverride) return customTimes;
      final split = (customTimes.length + 1) ~/ 2;
      final morning = customTimes.take(split).toList();
      final evening = customTimes.skip(split).toList();
      if (sundaySession == 'both') return customTimes;
      if (sundaySession == 'evening') {
        return evening.isNotEmpty ? evening : [customTimes.last];
      }
      return morning;
    }

    if (isSundayOverride) {
      if (sundaySession == 'both') {
        return walkSession == 'both' ? [time, eveningTime] : [time];
      }
      if (sundaySession == 'evening') {
        return walkSession == 'both' ? [eveningTime] : [time];
      }
      return [time];
    }

    return walkSession == 'both' ? [time, eveningTime] : [time];
  }
}
