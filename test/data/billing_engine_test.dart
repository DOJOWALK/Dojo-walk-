import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';
import 'package:walk_manager_pro/data/billing_engine.dart';
import 'package:walk_manager_pro/data/finance_data.dart';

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

  test('returns stable finance and booking payment form issue codes', () {
    expect(
      BillingEngine.financeFormIssue(title: ' ', amount: '100'),
      'finance_title_required',
    );
    expect(
      BillingEngine.financeFormIssue(title: 'Walk', amount: '0'),
      'finance_amount_invalid',
    );
    expect(
      BillingEngine.financeFormIssue(title: 'Walk', amount: '9007199254740992'),
      'finance_amount_invalid',
    );
    expect(
      BillingEngine.financeFormIssue(title: 'Walk', amount: '100'),
      isNull,
    );

    expect(
      BillingEngine.bookingSelectionIssue(
        hasActiveBooking: true, selectedBookingId: '',
      ),
      'booking_selection_required',
    );
    expect(
      BillingEngine.bookingSelectionIssue(
        hasActiveBooking: false, selectedBookingId: '',
      ),
      isNull,
    );
    expect(
      BillingEngine.bookingPaymentFormIssue(
        amount: 'x', due: 1000, paymentStatus: 'advance',
      ),
      'booking_payment_amount_invalid',
    );
    expect(
      BillingEngine.bookingPaymentFormIssue(
        amount: '100', due: 0, paymentStatus: 'advance',
      ),
      'booking_payment_no_due',
    );
    expect(
      BillingEngine.bookingPaymentFormIssue(
        amount: '1000', due: 1000, paymentStatus: 'advance',
      ),
      'booking_payment_advance_mismatch',
    );
    expect(
      BillingEngine.bookingPaymentFormIssue(
        amount: '999', due: 1000, paymentStatus: 'paid',
      ),
      'booking_payment_paid_mismatch',
    );
    expect(
      BillingEngine.bookingPaymentFormIssue(
        amount: '1000', due: 1000, paymentStatus: 'paid',
      ),
      isNull,
    );
  });

  test('validates new finance entries and supported payment metadata', () {
    expect(() => BillingEngine.validateFinanceEntry(
      id: 'p1', title: 'Buddy', amount: 500, isPayment: true,
      paymentMethod: 'upi', paymentStatus: 'advance',
    ), returnsNormally);
    expect(() => BillingEngine.validateFinanceEntry(
      id: '', title: 'Buddy', amount: 500, isPayment: true,
    ), throwsArgumentError);
    expect(() => BillingEngine.validateFinanceEntry(
      id: 'p2', title: ' ', amount: 500, isPayment: true,
    ), throwsArgumentError);
    expect(() => BillingEngine.validateFinanceEntry(
      id: 'p3', title: 'Buddy', amount: 0, isPayment: true,
    ), throwsArgumentError);
    expect(() => BillingEngine.validateFinanceEntry(
      id: 'p3-large', title: 'Buddy', amount: 9007199254740992,
      isPayment: true,
    ), throwsArgumentError);
    expect(() => BillingEngine.validateFinanceEntry(
      id: 'p4', title: 'Buddy', amount: 500, isPayment: true,
      paymentMethod: 'card',
    ), throwsArgumentError);
    expect(() => BillingEngine.validateFinanceEntry(
      id: 'p5', title: 'Buddy', amount: 500, isPayment: true,
      paymentStatus: 'settled',
    ), throwsArgumentError);
  });

  test('booking payment validation preserves advance and paid rules', () {
    expect(BillingEngine.isValidBookingPayment(
      amount: 999, due: 1000, paymentStatus: 'advance',
    ), isTrue);
    expect(BillingEngine.isValidBookingPayment(
      amount: 1000, due: 1000, paymentStatus: 'advance',
    ), isFalse);
    expect(BillingEngine.isValidBookingPayment(
      amount: 1000, due: 1000, paymentStatus: 'paid',
    ), isTrue);
    expect(BillingEngine.isValidBookingPayment(
      amount: 999, due: 1000, paymentStatus: 'paid',
    ), isFalse);
    expect(BillingEngine.isValidBookingPayment(
      amount: 0, due: 1000, paymentStatus: 'paid',
    ), isFalse);
    expect(BillingEngine.isValidBookingPayment(
      amount: 100, due: 0, paymentStatus: 'advance',
    ), isFalse);
  });

  test('booking payment totals preserve legacy single-booking matching', () {
    final one = booking(
      id: 'booking-1', plan: 'monthly_once', start: DateTime(2026, 12, 1),
    );
    final two = booking(
      id: 'booking-2', plan: 'monthly_once', start: DateTime(2026, 12, 2),
    );
    FinanceEntry payment({
      required String id,
      required int amount,
      String? bookingId,
      String? customerId,
    }) => FinanceEntry(
      id: id, title: 'Buddy', amount: amount,
      date: DateTime(2026, 12, 5),
      bookingId: bookingId, customerId: customerId,
    );

    expect(BillingEngine.bookingPaymentsReceived(
      booking: one,
      bookings: [one],
      payments: [
        payment(id: 'linked', amount: 300, bookingId: one.id),
        payment(id: 'legacy', amount: 200, customerId: 'customer-1'),
      ],
      month: month,
    ), 500);

    expect(BillingEngine.bookingPaymentsReceived(
      booking: one,
      bookings: [one, two],
      payments: [
        payment(id: 'linked', amount: 300, bookingId: one.id),
        payment(id: 'legacy', amount: 200, customerId: 'customer-1'),
      ],
      month: month,
    ), 300);
  });

  test('customer payment totals preserve booking and legacy customer matching', () {
    final one = booking(
      id: 'booking-1', plan: 'monthly_once', start: DateTime(2026, 12, 1),
    );
    final two = booking(
      id: 'booking-2', plan: 'monthly_once', start: DateTime(2026, 12, 2),
    );
    final owner = customer();
    final payments = [
      FinanceEntry(
        id: 'linked-1', title: owner.name, amount: 300,
        date: DateTime(2026, 12, 5), bookingId: one.id,
      ),
      FinanceEntry(
        id: 'linked-2', title: owner.name, amount: 400,
        date: DateTime(2026, 12, 6), bookingId: two.id,
      ),
      FinanceEntry(
        id: 'legacy-customer', title: owner.name, amount: 100,
        date: DateTime(2026, 12, 7), customerId: owner.id,
      ),
      FinanceEntry(
        id: 'old-month', title: owner.name, amount: 900,
        date: DateTime(2026, 11, 30), customerId: owner.id,
      ),
    ];

    expect(BillingEngine.customerPaymentsReceived(
      customerId: owner.id,
      customer: owner,
      bookings: [one, two],
      payments: payments,
      month: month,
    ), 800);
  });

  test('finance totals use consistent all-time and calendar-month aggregation', () {
    final entries = [
      FinanceEntry(id: 'dec', title: 'December', amount: 250,
        date: DateTime(2026, 12, 1)),
      FinanceEntry(id: 'dec-late', title: 'December late', amount: 75,
        date: DateTime(2026, 12, 31, 23, 59)),
      FinanceEntry(id: 'nov', title: 'November', amount: 900,
        date: DateTime(2026, 11, 30, 23, 59)),
    ];

    expect(BillingEngine.financeTotal(entries), 1225);
    expect(BillingEngine.financeTotalForMonth(entries, month), 325);
  });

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
