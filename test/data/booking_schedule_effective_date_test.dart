import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  test('booking schedule effective date survives cloud JSON round-trip', () {
    final effectiveFrom = DateTime(2026, 12, 15);
    final booking = WalkBooking(
      id: 'b1',
      customerId: 'c1',
      billingPlan: 'monthly_both',
      startDate: DateTime(2026, 11, 1),
      fee: 2999,
      days: const [1, 3, 5],
      time: '07:00',
      eveningTime: '18:00',
      walkSession: 'both',
      customTimes: const ['06:30', '08:00', '17:30', '19:00'],
      scheduleEffectiveFrom: effectiveFrom,
      previousSchedule: {
        'days': [2, 4],
        'time': '07:15',
        'eveningTime': '18:15',
        'walkSession': 'both',
        'sundaySession': 'off',
        'customTimes': ['07:15', '18:15'],
        'scheduleOverrides': <Map<String, dynamic>>[],
      },
      scheduleHistory: [
        {
          'effectiveFrom': '2026-12-05T00:00:00',
          'schedule': {
            'days': [2, 4],
            'time': '07:15',
            'eveningTime': '18:15',
            'walkSession': 'both',
            'sundaySession': 'off',
            'customTimes': ['07:15', '18:15'],
            'scheduleOverrides': <Map<String, dynamic>>[],
          },
        },
        {
          'effectiveFrom': '2026-12-10T00:00:00',
          'schedule': {
            'days': [1, 3, 5],
            'time': '07:30',
            'eveningTime': '18:30',
            'walkSession': 'both',
            'sundaySession': 'off',
            'customTimes': ['07:30', '18:30'],
            'scheduleOverrides': <Map<String, dynamic>>[],
          },
        },
      ],
    );

    final restored = WalkBooking.fromJson(booking.toJson());

    expect(restored.scheduleEffectiveFrom, effectiveFrom);
    expect(restored.customTimes, booking.customTimes);
    expect(restored.previousSchedule, booking.previousSchedule);
    expect(restored.scheduleHistory, booking.scheduleHistory);
    final copied = booking.copyWith(fee: 3200);
    expect(copied.scheduleEffectiveFrom, effectiveFrom);
    expect(copied.previousSchedule, booking.previousSchedule);
    expect(copied.scheduleHistory, booking.scheduleHistory);
  });

  test('legacy booking without schedule effective date remains unchanged', () {
    final booking = WalkBooking.fromJson({
      'id': 'b2',
      'customerId': 'c2',
      'billingPlan': 'monthly_once',
      'startDate': '2026-11-01T00:00:00',
      'fee': 1999,
      'days': [2, 4],
      'time': '07:00',
    });

    expect(booking.scheduleEffectiveFrom, isNull);
  });
}
