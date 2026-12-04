import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/walk_status_engine.dart';

void main() {
  final scheduledAm = DateTime(2026, 12, 4, 7);
  final scheduledPm = DateTime(2026, 12, 4, 19);

  test('Late begins at exactly scheduled time plus five minutes', () {
    expect(
      WalkStatusEngine.isLate(scheduledAm, scheduledAm.add(const Duration(minutes: 4, seconds: 59))),
      isFalse,
    );
    expect(
      WalkStatusEngine.isLate(scheduledAm, scheduledAm.add(const Duration(minutes: 5))),
      isTrue,
    );
  });

  test('AM and PM start availability begins at midnight and noon', () {
    expect(WalkStatusEngine.startAvailableAt(scheduledAm), DateTime(2026, 12, 4));
    expect(WalkStatusEngine.startAvailableAt(scheduledPm), DateTime(2026, 12, 4, 12));
  });

  test('Late remains startable until the exact four-hour expiry boundary', () {
    final lateButStartable = scheduledAm.add(const Duration(minutes: 6));
    expect(WalkStatusEngine.isLate(scheduledAm, lateButStartable), isTrue);
    expect(WalkStatusEngine.canStart(scheduledAm, lateButStartable), isTrue);

    final expiry = scheduledAm.add(const Duration(hours: 4));
    expect(WalkStatusEngine.isStartWindowExpired(scheduledAm, expiry), isTrue);
    expect(WalkStatusEngine.canStart(scheduledAm, expiry), isFalse);
    expect(WalkStatusEngine.isStartWindowExpired(
      scheduledAm,
      expiry.subtract(const Duration(milliseconds: 1)),
    ), isFalse);
  });

  test('walk outcome predicates use canonical status values', () {
    expect(WalkStatusEngine.isMissed('missed'), isTrue);
    expect(WalkStatusEngine.isUnavailable(false, 'owner_unavailable'), isTrue);
    expect(WalkStatusEngine.isUnavailable(true, 'completed'), isTrue);
    expect(WalkStatusEngine.isRescheduled('rescheduled'), isTrue);
    expect(WalkStatusEngine.isCompleted(
      finishedAt: DateTime(2026, 12, 4, 8),
      status: 'completed',
      customerUnavailable: false,
    ), isTrue);
    expect(WalkStatusEngine.isCompleted(
      finishedAt: DateTime(2026, 12, 4, 8),
      status: 'rescheduled',
      customerUnavailable: false,
    ), isFalse);
  });
}
