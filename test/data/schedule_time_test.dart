import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  group('Recurring schedule generation', () {
    test('ignores malformed legacy time slots instead of crashing', () {
      final data = AppData();
      final now = DateTime.now();
      data.customers = [
        WalkCustomer(
          id: 'legacy-1',
          name: 'Alex',
          phone: '',
          address: '',
          petName: 'Buddy',
          breed: '',
          age: 2,
          notes: '',
          fee: 0,
          days: [now.weekday],
          time: '25:90',
          eveningTime: '7pm',
          durationMinutes: 30,
          active: true,
        ),
      ];

      expect(data.upcoming(daysAhead: 1), isEmpty);
      expect(data.notificationCandidates(daysAhead: 1), isEmpty);
    });

    test('accepts valid 24-hour time slots', () {
      final data = AppData();
      final now = DateTime.now();
      data.customers = [
        WalkCustomer(
          id: 'customer-1',
          name: 'Alex',
          phone: '',
          address: '',
          petName: 'Buddy',
          breed: '',
          age: 2,
          notes: '',
          fee: 0,
          days: [now.weekday],
          time: '23:59',
          durationMinutes: 30,
          active: true,
        ),
      ];

      expect(data.notificationCandidates(daysAhead: 1), hasLength(1));
      expect(data.notificationCandidates(daysAhead: 1).single.at.hour, 23);
      expect(data.notificationCandidates(daysAhead: 1).single.at.minute, 59);
    });
  });
}
