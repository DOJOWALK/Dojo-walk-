import '../utils/business_time.dart';

/// Canonical walk timing and outcome rules shared by app screens and history
/// backfill. Session deadlines are fixed in the Asia/Kolkata business timezone.
abstract final class WalkStatusEngine {
  static const Duration lateThreshold = Duration(minutes: 5);
  static const Duration earlyStartWindow = Duration(minutes: 30);

  /// A walk can start 30 minutes before its scheduled time.
  static DateTime startAvailableAt(DateTime scheduledAt) =>
      scheduledAt.subtract(earlyStartWindow);

  /// Morning (before 12:00) closes at 11:00, afternoon (12:00-16:59)
  /// closes at 17:00, and evening (17:00 onward) closes at 22:00.
  /// Night sessions are not part of the DOJO WALK operating schedule.
  static DateTime startDeadlineAt(DateTime scheduledAt) {
    final hour = scheduledAt.hour;
    final deadlineHour = hour < 12 ? 11 : hour < 17 ? 17 : 22;
    return BusinessTime.at(
      scheduledAt.year,
      scheduledAt.month,
      scheduledAt.day,
      deadlineHour,
    );
  }

  /// Late is a display state, not a persisted walk status.
  static bool isLate(DateTime scheduledAt, DateTime now) =>
      !now.isBefore(scheduledAt.add(lateThreshold));

  /// The exact deadline is still startable; the walk expires immediately after.
  static bool isStartWindowExpired(DateTime scheduledAt, DateTime now) =>
      now.isAfter(startDeadlineAt(scheduledAt));

  static bool canStart(DateTime scheduledAt, DateTime now) =>
      !now.isBefore(startAvailableAt(scheduledAt)) &&
      !isStartWindowExpired(scheduledAt, now);

  static bool isMissed(String status) => status == 'missed';

  static bool isUnavailable(bool customerUnavailable, String status) =>
      customerUnavailable || status == 'owner_unavailable';

  static bool isRescheduled(String status) => status == 'rescheduled';

  static bool isCompleted({
    required DateTime? finishedAt,
    required String status,
    required bool customerUnavailable,
  }) =>
      finishedAt != null &&
      status == 'completed' &&
      !isMissed(status) &&
      !isUnavailable(customerUnavailable, status);
}
