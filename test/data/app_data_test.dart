import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';
import 'package:walk_manager_pro/utils/business_time.dart';

void main() {
  group('WalkCustomer.copyWith', () {
    final customer = WalkCustomer(
      id: 'customer-1',
      name: 'Alex',
      phone: '',
      address: '',
      petName: 'Buddy',
      breed: '',
      age: 3,
      notes: '',
      fee: 500,
      days: const [1, 2, 3],
      time: '07:00',
      eveningTime: '19:00',
      durationMinutes: 30,
      active: true,
    );

    test('preserves evening schedule when another field changes', () {
      final updated = customer.copyWith(active: false);
      expect(updated.eveningTime, '19:00');
      expect(updated.active, isFalse);
    });

    test('allows evening schedule to be changed or cleared', () {
      expect(customer.copyWith(eveningTime: '20:00').eveningTime, '20:00');
      expect(customer.copyWith(eveningTime: '').eveningTime, isEmpty);
    });
  });

  group('Customer and booking audit timestamps', () {
    test('customer audit timestamps survive JSON round trip', () {
      final created = BusinessTime.at(2026, 12, 1, 9);
      final updated = BusinessTime.at(2026, 12, 4, 10, 30);
      final customer = WalkCustomer(
        id: 'customer-audit',
        name: 'Alex',
        phone: '',
        address: '',
        petName: 'Buddy',
        breed: '',
        age: 2,
        notes: '',
        fee: 500,
        days: const [1, 2, 3],
        time: '07:00',
        durationMinutes: 30,
        active: true,
        createdAt: created,
        updatedAt: updated,
      );
      final restored = WalkCustomer.fromJson(customer.toJson());
      expect(restored.createdAt, created);
      expect(restored.updatedAt, updated);
    });

    test('booking audit timestamps survive JSON round trip', () {
      final created = BusinessTime.at(2026, 12, 1, 9);
      final updated = BusinessTime.at(2026, 12, 4, 10, 30);
      final booking = WalkBooking(
        id: 'booking-audit',
        customerId: 'customer-audit',
        billingPlan: 'monthly_both',
        startDate: BusinessTime.at(2026, 12, 1),
        fee: 2999,
        days: const [1, 2, 3],
        time: '07:00',
        createdAt: created,
        updatedAt: updated,
      );
      final restored = WalkBooking.fromJson(booking.toJson());
      expect(restored.createdAt, created);
      expect(restored.updatedAt, updated);
    });


    test('closing a booking preserves creation time and stamps update time', () {
      final created = BusinessTime.at(2026, 12, 1, 9);
      final closedAt = BusinessTime.at(2026, 12, 4, 10, 30);
      final booking = WalkBooking(
        id: 'booking-close',
        customerId: 'customer-audit',
        billingPlan: 'monthly_both',
        startDate: BusinessTime.at(2026, 12, 1),
        fee: 2999,
        days: const [1, 2, 3],
        time: '07:00',
        createdAt: created,
      );
      final closed = booking.close(closedAt, 'Completed');
      expect(closed.createdAt, created);
      expect(closed.updatedAt, closedAt);
      expect(closed.closedAt, closedAt);
    });

    test('legacy customer and booking records without audit fields remain readable', () {
      final customer = WalkCustomer(
        id: 'legacy-customer',
        name: 'Legacy',
        phone: '',
        address: '',
        petName: 'Buddy',
        breed: '',
        age: 2,
        notes: '',
        fee: 500,
        days: const [1],
        time: '07:00',
        durationMinutes: 30,
        active: true,
      );
      final booking = WalkBooking(
        id: 'legacy-booking',
        customerId: customer.id,
        billingPlan: 'monthly_both',
        startDate: BusinessTime.at(2026, 12, 1),
        fee: 2999,
        days: const [1],
        time: '07:00',
      );
      expect(WalkCustomer.fromJson(customer.toJson()).createdAt, isNull);
      expect(WalkBooking.fromJson(booking.toJson()).updatedAt, isNull);
    });
  });

}
