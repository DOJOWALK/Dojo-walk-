import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/utils/time_format.dart';

void main() {
  group('12-hour time formatting', () {
    test('formats midnight and noon correctly', () {
      expect(formatClock(DateTime(2026, 1, 1, 0, 0)), '12:00 AM');
      expect(formatClock(DateTime(2026, 1, 1, 12, 0)), '12:00 PM');
    });

    test('formats morning and evening times', () {
      expect(formatClock(DateTime(2026, 1, 1, 7, 5)), '7:05 AM');
      expect(formatClock(DateTime(2026, 1, 1, 18, 30)), '6:30 PM');
    });

    test('converts stored 24-hour values for display', () {
      expect(formatStoredTime('07:00'), '7:00 AM');
      expect(formatStoredTime('18:30'), '6:30 PM');
      expect(formatStoredTime('00:00'), '12:00 AM');
    });

    test('handles invalid legacy values safely', () {
      expect(formatStoredTime('25:90'), '—');
      expect(formatStoredTime('7pm'), '—');
    });
  });
}
