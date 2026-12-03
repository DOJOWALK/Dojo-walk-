import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  group('WalkBooking', () {
    test('closing a booking preserves its schedule and reason', () {
      final booking = WalkBooking(
        id: 'booking-1',
        customerId: 'customer-1',
        billingPlan: 'custom',
        startDate: DateTime(2026, 12, 1),
        fee: 500,
        days: const [1, 2, 3],
        time: '07:00',
        durationMinutes: 30,
        petId: 'pet-1',
        petName: 'Bruno',
      );

      final closed = booking.close(
        DateTime(2026, 12, 2, 10),
        'Customer requested service pause',
      );
      final restored = WalkBooking.fromJson(closed.toJson());

      expect(restored.isOpen, isFalse);
      expect(restored.closeReason, 'Customer requested service pause');
      expect(restored.closedAt, DateTime(2026, 12, 2, 10));
      expect(restored.days, [1, 2, 3]);
      expect(restored.fee, 500);
      expect(restored.petId, 'pet-1');
      expect(restored.petName, 'Bruno');
    });

    test('open booking remains open after JSON round-trip', () {
      final booking = WalkBooking(
        id: 'booking-2',
        customerId: 'customer-2',
        billingPlan: 'monthly_once',
        startDate: DateTime(2026, 12, 1),
        fee: 1999,
        days: const [1, 2, 3, 4, 5, 6],
        time: '08:00',
        durationMinutes: 30,
      );

      expect(WalkBooking.fromJson(booking.toJson()).isOpen, isTrue);
    });
  });
}
