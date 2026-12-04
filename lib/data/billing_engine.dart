import '../data/app_data.dart';
import '../utils/business_time.dart';

/// The single source of truth for booking and customer charges.
abstract final class BillingEngine {
  static DateTime _monthStart(DateTime month) => BusinessTime.at(month.year, month.month);

  static bool bookingAppliesInMonth(WalkBooking booking, DateTime month) {
    final start = _monthStart(month);
    final next = BusinessTime.at(start.year, start.month + 1);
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
    if (booking.billingPlan == 'monthly_both') return 2999;
    if (booking.billingPlan == 'monthly_once') return 1999;
    if (booking.billingPlan == 'temporary') {
      return walks.where((walk) =>
          walk.bookingId == booking.id &&
          walk.finishedAt != null &&
          !walk.customerUnavailable &&
          walk.status != 'missed' &&
          !walk.startedAt.isBefore(start) &&
          walk.startedAt.isBefore(next)).length * 75;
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
