import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/walk_status_engine.dart';

void main() {
  final morning = DateTime(2026, 12, 4, 8);
  final afternoon = DateTime(2026, 12, 4, 14);
  final evening = DateTime(2026, 12, 4, 21, 30);

  test('scheduled-slot matching uses minute precision', () {
    expect(WalkStatusEngine.sameScheduledSlot(morning, DateTime(2026, 12, 4, 8, 0, 59)), isTrue);
    expect(WalkStatusEngine.sameScheduledSlot(morning, DateTime(2026, 12, 4, 8, 1)), isFalse);
    expect(WalkStatusEngine.sameScheduledSlot(morning, DateTime(2026, 12, 5, 8)), isFalse);
  });

  test('start-window issue preserves early and deadline boundaries', () {
    expect(WalkStatusEngine.startWindowIssue(morning, DateTime(2026, 12, 4, 7, 29, 59)), 'too_early');
    expect(WalkStatusEngine.startWindowIssue(morning, DateTime(2026, 12, 4, 7, 30)), isNull);
    expect(WalkStatusEngine.startWindowIssue(morning, DateTime(2026, 12, 4, 11)), isNull);
    expect(WalkStatusEngine.startWindowIssue(morning, DateTime(2026, 12, 4, 11, 0, 1)), 'deadline_passed');
  });

  test('missed transition is idempotent for an already handled slot', () {\n    expect(WalkStatusEngine.missedTransitionIssue(slotAlreadyHandled: false), isNull);\n    expect(WalkStatusEngine.missedTransitionIssue(slotAlreadyHandled: true), 'walk_already_recorded');\n  });\n\n  test('unavailable reason normalization trims surrounding whitespace', () {\n    expect(WalkStatusEngine.normalizeUnavailableReason('  Customer not home  '), 'Customer not home');\n    expect(WalkStatusEngine.normalizeUnavailableReason('   '), isEmpty);\n  });\n\n  test('walk interval overlap treats touching endpoints as available', () {
    final start = DateTime(2026, 12, 4, 8);
    final end = DateTime(2026, 12, 4, 8, 30);
    expect(WalkStatusEngine.intervalsOverlap(
      firstStart: start, firstEnd: end,
      secondStart: DateTime(2026, 12, 4, 8, 29),
      secondEnd: DateTime(2026, 12, 4, 9),
    ), isTrue);
    expect(WalkStatusEngine.intervalsOverlap(
      firstStart: start, firstEnd: end,
      secondStart: end,
      secondEnd: DateTime(2026, 12, 4, 9),
    ), isFalse);
  });

  test('completed duration is persisted in whole seconds', () {
    expect(
      WalkStatusEngine.completedDurationSeconds(
        DateTime(2026, 12, 4, 8),
        DateTime(2026, 12, 4, 8, 30, 12, 999),
      ),
      18012,
    );
  });

  test('Late begins exactly five minutes after scheduled time', () {
    expect(WalkStatusEngine.isLate(morning, morning.add(const Duration(minutes: 4, seconds: 59))), isFalse);
    expect(WalkStatusEngine.isLate(morning, morning.add(const Duration(minutes: 5))), isTrue);
  });

  test('Walk can start 30 minutes early, but not earlier', () {
    expect(WalkStatusEngine.startAvailableAt(morning), DateTime(2026, 12, 4, 7, 30));
    expect(WalkStatusEngine.canStart(morning, morning.subtract(const Duration(minutes: 30))), isTrue);
    expect(WalkStatusEngine.canStart(morning, morning.subtract(const Duration(minutes: 30, seconds: 1))), isFalse);
  });

  test('Session deadlines are Morning 11, Afternoon 17 and Evening 22', () {
    expect(WalkStatusEngine.startDeadlineAt(morning), DateTime(2026, 12, 4, 11));
    expect(WalkStatusEngine.startDeadlineAt(afternoon), DateTime(2026, 12, 4, 17));
    expect(WalkStatusEngine.startDeadlineAt(evening), DateTime(2026, 12, 4, 22));
  });

  test('Late walk remains startable through the exact session deadline', () {
    final deadline = WalkStatusEngine.startDeadlineAt(morning);
    expect(WalkStatusEngine.isLate(morning, deadline), isTrue);
    expect(WalkStatusEngine.isStartWindowExpired(morning, deadline), isFalse);
    expect(WalkStatusEngine.canStart(morning, deadline), isTrue);
    expect(WalkStatusEngine.isStartWindowExpired(morning, deadline.add(const Duration(milliseconds: 1))), isTrue);
    expect(WalkStatusEngine.canStart(morning, deadline.add(const Duration(milliseconds: 1))), isFalse);
  });

  test('Evening walk deadline is independent of its scheduled start time', () {
    final scheduled = DateTime(2026, 12, 4, 21, 45);
    final deadline = WalkStatusEngine.startDeadlineAt(scheduled);
    expect(deadline, DateTime(2026, 12, 4, 22));
    expect(WalkStatusEngine.canStart(scheduled, DateTime(2026, 12, 4, 21, 59)), isTrue);
    expect(WalkStatusEngine.canStart(scheduled, DateTime(2026, 12, 4, 22, 1)), isFalse);
  });

  test('persisted walk status tokens remain stable for cloud records', () {
    expect(WalkStatusEngine.completedStatus, 'completed');
    expect(WalkStatusEngine.missedStatus, 'missed');
    expect(WalkStatusEngine.unavailableStatus, 'owner_unavailable');
    expect(WalkStatusEngine.rescheduledStatus, 'rescheduled');
  });

  test('walk outcome predicates use canonical status values', () {
    expect(WalkStatusEngine.isMissed(WalkStatusEngine.missedStatus), isTrue);
    expect(WalkStatusEngine.isUnavailable(false, WalkStatusEngine.unavailableStatus), isTrue);
    expect(WalkStatusEngine.isUnavailable(true, WalkStatusEngine.completedStatus), isTrue);
    expect(WalkStatusEngine.isRescheduled(WalkStatusEngine.rescheduledStatus), isTrue);
    expect(WalkStatusEngine.isCompleted(
      finishedAt: DateTime(2026, 12, 4, 8),
      status: WalkStatusEngine.completedStatus,
      customerUnavailable: false,
    ), isTrue);
    expect(WalkStatusEngine.isCompleted(
      finishedAt: DateTime(2026, 12, 4, 8),
      status: WalkStatusEngine.rescheduledStatus,
      customerUnavailable: false,
    ), isFalse);
  });
}
