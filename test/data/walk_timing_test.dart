import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  group('Walk start timing rules', () {
    final scheduled = DateTime(2026, 12, 3, 9, 30);

    test('Late begins exactly five minutes after scheduled time', () {
      expect(isWalkLate(scheduled, DateTime(2026, 12, 3, 9, 34, 59)), isFalse);
      expect(isWalkLate(scheduled, DateTime(2026, 12, 3, 9, 35)), isTrue);
    });

    test('AM walk becomes startable from midnight on its scheduled date', () {
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 2, 23, 59, 59)), isFalse);
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 0)), isTrue);
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 9, 29, 59)), isTrue);
    });

    test('PM walk becomes startable from noon on its scheduled date', () {
      final eveningWalk = DateTime(2026, 12, 3, 19);
      expect(canStartWalkAt(eveningWalk, DateTime(2026, 12, 3, 11, 59, 59)), isFalse);
      expect(canStartWalkAt(eveningWalk, DateTime(2026, 12, 3, 12)), isTrue);
      expect(canStartWalkAt(eveningWalk, DateTime(2026, 12, 3, 18, 59)), isTrue);
      expect(canStartWalkAt(eveningWalk, DateTime(2026, 12, 3, 23)), isFalse);
    });

    test('walk can start during the complete four-hour window', () {
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 9, 35)), isTrue);
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 13, 29, 59)), isTrue);
      expect(isWalkStartWindowExpired(scheduled, DateTime(2026, 12, 3, 13, 29, 59)), isFalse);
    });

    test('walk expires at exactly four hours', () {
      expect(canStartWalkAt(scheduled, DateTime(2026, 12, 3, 13, 30)), isFalse);
      expect(isWalkStartWindowExpired(scheduled, DateTime(2026, 12, 3, 13, 30)), isTrue);
    });

    test('a late-evening walk remains startable after midnight until its cutoff', () {
      final eveningWalk = DateTime(2026, 12, 3, 22);
      expect(canStartWalkAt(eveningWalk, DateTime(2026, 12, 4, 1, 59)), isTrue);
      expect(isWalkStartWindowExpired(eveningWalk, DateTime(2026, 12, 4, 1, 59)), isFalse);
      expect(canStartWalkAt(eveningWalk, DateTime(2026, 12, 4, 2)), isFalse);
      expect(isWalkStartWindowExpired(eveningWalk, DateTime(2026, 12, 4, 2)), isTrue);
    });
  });
}
