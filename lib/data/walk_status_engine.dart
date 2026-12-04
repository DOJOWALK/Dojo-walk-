import '../utils/business_time.dart';

/// Canonical walk timing and outcome rules shared by app screens and history
/// backfill. Session deadlines are fixed in the Asia/Kolkata business timezone.
abstract final class WalkStatusEngine {
  // Persisted walk outcome values. Keep these tokens stable for Cloudflare/D1
  // records and legacy history.
  static const String completedStatus = 'completed';
  static const String missedStatus = 'missed';
  static const String unavailableStatus = 'owner_unavailable';
  static const String rescheduledStatus = 'rescheduled';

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

  /// Scheduled-slot identity is minute-precision, matching persisted walk rules.
  static bool sameScheduledSlot(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day &&
      first.hour == second.hour &&
      first.minute == second.minute;

  static String? scheduledTimeChangeInputIssue({required DateTime scheduledAt,
    required DateTime newAt, required String reason, required DateTime now}) {
    if (scheduledAt.year != newAt.year || scheduledAt.month != newAt.month ||
        scheduledAt.day != newAt.day) return 'time_change_same_date_required';
    if (reason.trim().isEmpty) return 'time_change_reason_required';
    if (sameScheduledSlot(scheduledAt, newAt)) return 'time_change_same_slot';
    if (newAt.isBefore(now)) return 'time_change_must_be_future';
    if (newAt.isAfter(startDeadlineAt(newAt))) return 'time_change_outside_session';
    return null;
  }

  static String? scheduledTimeChangeSourceIssue({required bool alreadyHandled,
    required bool active, required bool sourceDeadlinePassed}) {
    if (alreadyHandled || active) return 'time_change_walk_already_handled';
    if (sourceDeadlinePassed) return 'time_change_source_missed';
    return null;
  }

  /// True when two walk intervals overlap; touching endpoints are allowed.
  static bool intervalsOverlap({
    required DateTime firstStart,
    required DateTime firstEnd,
    required DateTime secondStart,
    required DateTime secondEnd,
  }) => firstStart.isBefore(secondEnd) && secondStart.isBefore(firstEnd);

  /// Identifies a source walk by customer, booking and minute-precision slot.
  static bool isSourceWalk({required String walkCustomerId, required String walkBookingId,
    required DateTime walkScheduledAt, required String customerId,
    required String bookingId, required DateTime sourceAt}) =>
      walkCustomerId == customerId &&
      (walkBookingId == bookingId ||
          (walkBookingId.isEmpty && bookingId.startsWith('legacy-'))) &&
      sameScheduledSlot(walkScheduledAt, sourceAt);

  static String? makeUpDuplicateIssue({required bool alreadyCreated}) =>
      alreadyCreated ? 'makeup_already_created' : null;

  static String? sundayMakeUpQuotaIssue({required bool isSunday,
    required int existingForSourceBookingAndDay}) =>
      isSunday && existingForSourceBookingAndDay >= 2
          ? 'sunday_makeup_limit_reached' : null;

  /// A missed transition is idempotent once a record exists for its slot.
  static String? missedTransitionIssue({required bool slotAlreadyHandled}) =>
      slotAlreadyHandled ? 'walk_already_recorded' : null;

  /// Keep unavailable-reason normalization consistent across entry points.
  static String normalizeUnavailableReason(String reason) => reason.trim();

  /// Duration persisted for a completed walk, in whole seconds.
  static int completedDurationSeconds(DateTime startedAt, DateTime finishedAt) =>
      finishedAt.difference(startedAt).inSeconds;

  /// Shared start-window policy used by all walk-start entry points.
  static String? startWindowIssue(DateTime scheduledAt, DateTime now) {
    if (now.isBefore(startAvailableAt(scheduledAt))) return 'too_early';
    if (isStartWindowExpired(scheduledAt, now)) return 'deadline_passed';
    return null;
  }

  static bool isMissed(String status) => status == missedStatus;

  static bool isUnavailable(bool customerUnavailable, String status) =>
      customerUnavailable || status == unavailableStatus;

  static bool isRescheduled(String status) => status == rescheduledStatus;

  static bool isCompleted({
    required DateTime? finishedAt,
    required String status,
    required bool customerUnavailable,
  }) =>
      finishedAt != null &&
      status == completedStatus &&
      !isMissed(status) &&
      !isUnavailable(customerUnavailable, status);
}
