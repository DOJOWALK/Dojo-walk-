import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  group('Walk start timing rules', () {
    final scheduled = DateTime(2026, 12, 3, 9, 30);

    test('Late begins exactly five minutes after scheduled time', () {
      expect(isWalkLate(scheduled, DateTime(2026, 12, 3, 9, 34, 59)), isFalse);
      expect(isWalkLate(scheduled, DateTime(2026, 12, 3, 9, 35)), isTrue);
    });

    test('walk can start 30 minutes before its scheduled time', () {
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 8, 59, 59)), isFalse);
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 9)), isTrue);
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 9, 30)), isTrue);
    });

    test('Morning walks share the 11 AM final start deadline', () {
      expect(canStartWalkAt(DateTime(2026, 12, 3, 6), DateTime(2026, 12, 3, 10, 59, 59)), isTrue);
      expect(canStartWalkAt(DateTime(2026, 12, 3, 8), DateTime(2026, 12, 3, 11)), isTrue);
      expect(canStartWalkAt(DateTime(2026, 12, 3, 9), DateTime(2026, 12, 3, 11, 0, 1)), isFalse);
      expect(isWalkStartWindowExpired(DateTime(2026, 12, 3, 9), DateTime(2026, 12, 3, 11)), isFalse);
    });

    test('Afternoon walks share the 5 PM final start deadline', () {
      final afternoon = DateTime(2026, 12, 3, 14);
      expect(canStartWalkAt(afternoon, DateTime(2026, 12, 3, 16, 59, 59)), isTrue);
      expect(canStartWalkAt(afternoon, DateTime(2026, 12, 3, 17)), isTrue);
      expect(canStartWalkAt(afternoon, DateTime(2026, 12, 3, 17, 0, 1)), isFalse);
    });

    test('Evening walks share the 10 PM final start deadline', () {
      final evening = DateTime(2026, 12, 3, 21, 30);
      expect(canStartWalkAt(evening, DateTime(2026, 12, 3, 21)), isTrue);
      expect(canStartWalkAt(evening, DateTime(2026, 12, 3, 22)), isTrue);
      expect(canStartWalkAt(evening, DateTime(2026, 12, 3, 22, 0, 1)), isFalse);
    });

    test('Evening walk can finish after its start deadline', () {
      final evening = DateTime(2026, 12, 3, 21, 45);
      expect(canStartWalkAt(evening, DateTime(2026, 12, 3, 21, 59)), isTrue);
      // Start eligibility is evaluated only before the walk starts; the live
      // activeWalk is not subject to this predicate or auto-missed processing.
      expect(isWalkStartWindowExpired(evening, DateTime(2026, 12, 3, 22, 1)), isTrue);
    });
  });
}
