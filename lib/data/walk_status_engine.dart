import '../utils/business_time.dart';

/// Canonical walk timing and outcome rules shared by app screens.
abstract final class WalkStatusEngine {
  static const Duration lateThreshold = Duration(minutes: 5);
  static const Duration startGracePeriod = Duration(hours: 4);

  /// A scheduled walk becomes Late exactly five minutes after its scheduled time.
  static bool isLate(DateTime scheduledAt, DateTime now) =>
      !now.isBefore(scheduledAt.add(lateThreshold));

  /// Start is no longer allowed at the exact four-hour boundary.
  static bool isStartWindowExpired(DateTime scheduledAt, DateTime now) =>
      !now.isBefore(scheduledAt.add(startGracePeriod));

  /// AM walks unlock at midnight; PM walks unlock at noon on their scheduled day.
  static DateTime startAvailableAt(DateTime scheduledAt) =>
      BusinessTime.at(
        scheduledAt.year,
        scheduledAt.month,
        scheduledAt.day,
        scheduledAt.hour >= 12 ? 12 : 0,
      );

  /// Late status is display-only: it does not prevent starting before expiry.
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
