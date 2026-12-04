import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/schedule_engine.dart';

void main() {
  group('ScheduleEngine date overrides', () {
    test('changes only the matching date and original slot', () {
      final overrides = [
        {
          'originalAt': '2026-12-07T07:00:00+05:30',
          'newAt': '2026-12-07T08:30:00+05:30',
        },
      ];

      expect(
        ScheduleEngine.applyDateOverrides(
          times: const ['7:00', '18:00'],
          day: DateTime(2026, 12, 7),
          overrides: overrides,
        ),
        const ['08:30', '18:00'],
      );
      expect(
        ScheduleEngine.applyDateOverrides(
          times: const ['07:00', '18:00'],
          day: DateTime(2026, 12, 8),
          overrides: overrides,
        ),
        const ['07:00', '18:00'],
      );
    });

    test('ignores malformed audit entries without changing the slot', () {
      expect(
        ScheduleEngine.applyDateOverrides(
          times: const ['07:00'],
          day: DateTime(2026, 12, 7),
          overrides: const [
            {'originalAt': 'not-a-date', 'newAt': 'also-not-a-date'},
          ],
        ),
        const ['07:00'],
      );
    });
  });
}
