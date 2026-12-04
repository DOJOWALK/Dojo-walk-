import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/utils/business_time.dart';

void main() {
  setUpAll(BusinessTime.initialize);

  group('BusinessTime', () {
    test('interprets legacy offset-free timestamps as India local time', () {
      final parsed = BusinessTime.parse('2026-12-04T09:30:00');
      expect(parsed.year, 2026);
      expect(parsed.month, 12);
      expect(parsed.day, 4);
      expect(parsed.hour, 9);
      expect(parsed.minute, 30);
      expect(parsed.timeZoneName, 'IST');
      expect(parsed.toUtc(), DateTime.utc(2026, 12, 4, 4));
    });

    test('converts explicit UTC instants to India local time', () {
      final parsed = BusinessTime.parse('2026-12-04T04:00:00Z');
      expect(parsed.hour, 9);
      expect(parsed.minute, 30);
      expect(parsed.toUtc(), DateTime.utc(2026, 12, 4, 4));
    });


    test('serializes actual event instants as IST with an explicit offset', () {
      final serialized = BusinessTime.serialize(
        DateTime.utc(2026, 12, 4, 4),
      );
      expect(serialized, '2026-12-04T09:30:00.000+05:30');
    });

    test('serializes calendar wall time with an explicit India offset', () {
      final serialized = BusinessTime.serializeWall(
        BusinessTime.at(2026, 12, 4, 9, 30),
      );
      expect(serialized, '2026-12-04T09:30:00.000+05:30');
    });
  });
}
