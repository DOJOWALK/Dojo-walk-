import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';
import 'package:walk_manager_pro/data/billing_engine.dart';

void main() {
  final month = DateTime(2026, 12, 10);

  WalkCustomer customer() => const WalkCustomer(
        id: 'customer-1',
        name: 'Bruno owner',
        phone: '',
        address: '',
        petName: 'Bruno',
        breed: '',
        age: 0,
        notes: '',
        fee: 0,
        days: [1, 2, 3],
        time: '07:00',
        durationMinutes: 30,
        active: true,
      );

  WalkBooking booking({
    required String id,
    required String plan,
    required DateTime start,
    DateTime? closedAt,
    int fee = 0,
  }) =>
      WalkBooking(
        id: id,
        customerId: 'customer-1',
        billingPlan: plan,
        startDate: start,
        closedAt: closedAt,
        fee: fee,
        days: const [1, 2, 3],
        time: '07:00',
      );

  test('charges both old and new bookings that overlap the same month', () {
    final oldBooking = booking(
      id: 'old-booking',
      plan: 'monthly_both',
      start: DateTime(2026, 11, 1),
      closedAt: DateTime(2026, 12, 15),
    );
    final newBooking = booking(
      id: 'new-booking',
      plan: 'monthly_once',
      start: DateTime(2026, 12, 15),
    );

    final charge = BillingEngine.customerCharge(
      customer: customer(),
      bookings: [oldBooking, newBooking],
      walks: const [],
      month: month,
    );

    expect(charge, 4998);
  });

  test('does not charge a booking closed before the month starts', () {
    final oldBooking = booking(
      id: 'old-booking',
      plan: 'monthly_both',
      start: DateTime(2026, 11, 1),
      closedAt: DateTime(2026, 12, 1),
    );

    expect(
      BillingEngine.customerCharge(
        customer: customer(),
        bookings: [oldBooking],
        walks: const [],
        month: month,
      ),
      0,
    );
  });

  test('excludes no-charge make-up bookings from customer charges', () {
    final mainBooking = booking(
      id: 'main-booking',
      plan: 'monthly_once',
      start: DateTime(2026, 12, 1),
    );
    final makeupBooking = booking(
      id: 'makeup-booking',
      plan: 'makeup',
      start: DateTime(2026, 12, 12),
    );

    expect(
      BillingEngine.customerCharge(
        customer: customer(),
        bookings: [mainBooking, makeupBooking],
        walks: const [],
        month: month,
      ),
      1999,
    );
  });
}
