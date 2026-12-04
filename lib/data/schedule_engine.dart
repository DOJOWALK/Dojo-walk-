import '../utils/business_time.dart';

/// Shared schedule-time selection rules for customers and bookings.
abstract final class ScheduleEngine {
  /// Returns the configured walk times for [day], including Sunday overrides.
  ///
  /// Custom times are split into morning/evening halves on Sundays. When an
  /// evening-only Sunday has no evening custom time, the final custom time is
  /// retained as the fallback, matching the legacy schedule behavior.
  /// Applies date-specific one-off changes without mutating recurring slots.
  /// Invalid or unrelated audit entries are ignored safely.
  static List<String> applyDateOverrides({
    required List<String> times,
    required DateTime day,
    required List<Map<String, dynamic>> overrides,
  }) => times.map((slot) {
    final parts = slot.trim().split(':');
    if (parts.length != 2) return slot;
    final hour = int.tryParse(parts[0]) ?? -1;
    final minute = int.tryParse(parts[1]) ?? -1;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return slot;
    final normalizedSlot = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    for (final override in overrides) {
      final original = BusinessTime.tryParse(override['originalAt'] as String?);
      final replacement = BusinessTime.tryParse(override['newAt'] as String?);
      if (original == null || replacement == null ||
          original.year != day.year || original.month != day.month ||
          original.day != day.day ||
          '${original.hour.toString().padLeft(2, '0')}:${original.minute.toString().padLeft(2, '0')}' != normalizedSlot) {
        continue;
      }
      return '${replacement.hour.toString().padLeft(2, '0')}:${replacement.minute.toString().padLeft(2, '0')}';
    }
    return slot;
  }).toList();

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
