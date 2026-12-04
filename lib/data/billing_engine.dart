import '../data/app_data.dart';
import '../utils/business_time.dart';
import 'finance_data.dart';
import 'booking_lifecycle_engine.dart';

/// The single source of truth for booking and customer charges.
abstract final class BillingEngine {
  static DateTime _monthStart(DateTime month) => BusinessTime.startOfMonth(month);

  /// Validates newly-created finance records without rewriting legacy records.
  static void validateFinanceEntry({
    required String id,
    required String title,
    required int amount,
    required bool isPayment,
    String paymentMethod = 'cash',
    String paymentStatus = 'advance',
  }) {
    if (id.trim().isEmpty) throw ArgumentError('Finance entry ID is required.');
    if (title.trim().isEmpty) throw ArgumentError('Finance entry title is required.');
    if (amount <= 0 || amount > 9007199254740991) {
      throw ArgumentError('Finance amount must be a positive safe integer.');
    }
    if (isPayment) {
      if (!const {'cash', 'upi'}.contains(paymentMethod)) {
        throw ArgumentError('Unsupported payment method.');
      }
      if (!const {'advance', 'paid'}.contains(paymentStatus)) {
        throw ArgumentError('Unsupported payment status.');
      }
    }
  }

  /// Shared form-level checks used by Finance and Customer Profile screens.
  static String? financeFormIssue({
    required String title,
    required String amount,
  }) {
    if (title.trim().isEmpty) return 'finance_title_required';
    final value = int.tryParse(amount.trim());
    if (value == null || value <= 0 || value > 9007199254740991) {
      return 'finance_amount_invalid';
    }
    return null;
  }

  static String? bookingSelectionIssue({
    required bool hasActiveBooking,
    required String selectedBookingId,
  }) => hasActiveBooking && selectedBookingId.trim().isEmpty
      ? 'booking_selection_required'
      : null;

  /// Stable payment-form issue codes; localized copy remains in the UI.
  static String? bookingPaymentFormIssue({
    required String amount,
    required int due,
    required String paymentStatus,
  }) {
    final value = int.tryParse(amount.trim());
    if (value == null || value <= 0) return 'booking_payment_amount_invalid';
    if (due <= 0) return 'booking_payment_no_due';
    if (!isValidBookingPayment(
      amount: value, due: due, paymentStatus: paymentStatus,
    )) {
      return paymentStatus == 'paid'
          ? 'booking_payment_paid_mismatch'
          : 'booking_payment_advance_mismatch';
    }
    return null;
  }

  /// Keeps the existing booking payment rule in the domain layer.
  static bool isValidBookingPayment({
    required int amount,
    required int due,
    required String paymentStatus,
  }) {
    if (due <= 0 || amount <= 0 || amount > due) return false;
    if (paymentStatus == 'advance') return amount < due;
    if (paymentStatus == 'paid') return amount == due;
    return false;
  }

  static int bookingPaymentsReceived({
    required WalkBooking booking,
    required List<WalkBooking> bookings,
    required List<FinanceEntry> payments,
    required DateTime month,
  }) {
    final customerBookings = bookings
        .where((item) => item.customerId == booking.customerId)
        .toList();
    return payments.where((entry) =>
        BusinessTime.isSameMonth(entry.date, month) &&
        (entry.bookingId == booking.id ||
         (customerBookings.length == 1 &&
          entry.bookingId == null &&
          entry.customerId == booking.customerId)))
        .fold<int>(0, (sum, entry) => sum + entry.amount);
  }

  static int customerPaymentsReceived({
    required String customerId,
    required WalkCustomer? customer,
    required List<WalkBooking> bookings,
    required List<FinanceEntry> payments,
    required DateTime month,
  }) {
    final customerBookings = bookings.where((booking) =>
      booking.customerId == customerId &&
      booking.startDate.isBefore(BusinessTime.startOfNextMonth(month)) &&
      (booking.closedAt == null ||
       booking.closedAt!.isAfter(BusinessTime.startOfMonth(month)))).toList();
    final bookingIds = customerBookings.map((booking) => booking.id).toSet();
    return payments.where((entry) {
      if (!BusinessTime.isSameMonth(entry.date, month)) return false;
      if (customerBookings.isNotEmpty) {
        return (entry.bookingId != null && bookingIds.contains(entry.bookingId)) ||
          (entry.bookingId == null && entry.customerId == customerId);
      }
      return entry.customerId == customerId ||
        (entry.customerId == null && customer != null &&
         entry.title.trim().toLowerCase() == customer.name.trim().toLowerCase());
    }).fold<int>(0, (sum, entry) => sum + entry.amount);
  }

  /// Aggregates finance records using the same month boundary everywhere.
  static int financeTotal(Iterable<FinanceEntry> entries) =>
      entries.fold<int>(0, (sum, entry) => sum + entry.amount);

  static int financeTotalForMonth(
    Iterable<FinanceEntry> entries,
    DateTime month,
  ) => financeTotal(entries.where(
        (entry) => BusinessTime.isSameMonth(entry.date, month),
      ));

  static bool bookingAppliesInMonth(WalkBooking booking, DateTime month) {
    final start = _monthStart(month);
    final next = BusinessTime.startOfNextMonth(start);
    return booking.startDate.isBefore(next) &&
        (booking.closedAt == null || booking.closedAt!.isAfter(start));
  }

  static int bookingCharge({
    required WalkBooking booking,
    required List<WalkRecord> walks,
    required DateTime month,
  }) {
    if (!bookingAppliesInMonth(booking, month) ||
        booking.billingPlan == 'makeup') return 0;

    final start = _monthStart(month);
    final next = BusinessTime.at(start.year, start.month + 1);
    if (booking.billingPlan == 'monthly_both' ||
        booking.billingPlan == 'monthly_once') {
      return BookingLifecycleEngine.upgradePlanMonthlyCharge(booking.billingPlan);
    }
    if (booking.billingPlan == 'temporary') {
      return walks.where((walk) =>
          walk.bookingId == booking.id &&
          walk.finishedAt != null &&
          !walk.customerUnavailable &&
          walk.status != 'missed' &&
          !walk.startedAt.isBefore(start) &&
          walk.startedAt.isBefore(next)).length *
          BookingLifecycleEngine.upgradePlanFee('temporary');
    }
    return booking.fee;
  }

  /// Sums every booking that overlaps the month, including older closed
  /// bookings that were active during part of the month. Make-up bookings
  /// are deliberately excluded because they are linked, one-time, no-charge
  /// service records.
  static int customerCharge({
    required WalkCustomer customer,
    required List<WalkBooking> bookings,
    required List<WalkRecord> walks,
    required DateTime month,
  }) {
    final customerBookings =
        bookings.where((booking) => booking.customerId == customer.id).toList();
    if (customerBookings.isNotEmpty) {
      return customerBookings.fold<int>(
        0,
        (total, booking) => total +
            bookingCharge(booking: booking, walks: walks, month: month),
      );
    }

    if (!customer.active) return 0;
    if (customer.billingPlan == 'monthly_both') return 2999;
    if (customer.billingPlan == 'monthly_once') return 1999;
    if (customer.billingPlan == 'temporary') {
      final start = _monthStart(month);
      final next = BusinessTime.at(start.year, start.month + 1);
      return walks.where((walk) =>
          walk.customerId == customer.id &&
          walk.finishedAt != null &&
          !walk.customerUnavailable &&
          walk.status != 'missed' &&
          !walk.startedAt.isBefore(start) &&
          walk.startedAt.isBefore(next)).length * 75;
    }
    return customer.fee;
  }
}
