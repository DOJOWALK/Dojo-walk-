/// Canonical pricing and billing policies for DOJO WALK.
///
/// Amounts are whole rupees in the current product contract. The persistence
/// layer stores the same values as integer minor units when currency precision
/// is introduced; no floating-point arithmetic is used here.
abstract final class PricingEngine {
  static const int standardPerWalkRate = 100;
  static const int standardWalkDurationMinutes = 30;

  static const Map<String, int> monthlyPublishedPrices = {
    'monthly_single': 1999,
    'monthly_double': 2999,
    'monthly_triple': 3999,
    'monthly_quad': 4999,
    // Backward-compatible IDs already stored by existing bookings.
    'monthly_once': 1999,
    'monthly_both': 2999,
  };

  static const Map<String, int> temporaryDailyPrices = {
    'temporary_single': 99,
    'temporary_double': 180,
    'temporary_triple': 270,
    'temporary_quad': 360,
  };

  static const Set<String> billingStatuses = {
    'draft', 'generated', 'pending', 'partially_paid', 'paid',
    'overdue', 'cancelled', 'refunded',
  };

  static const Set<String> paymentStatuses = {
    'unpaid', 'partially_paid', 'paid', 'overpaid_review',
    'partially_refunded', 'refunded',
  };

  static int monthlyPublishedPrice(String planId) {
    final value = monthlyPublishedPrices[planId];
    if (value == null) throw ArgumentError('Unsupported monthly plan.');
    return value;
  }

  static int temporaryDailyPrice(String planId) {
    final value = temporaryDailyPrices[planId];
    if (value == null) throw ArgumentError('Unsupported temporary plan.');
    return value;
  }

  static int standardDailyValue({required int walksPerDay, int? rate}) {
    if (walksPerDay < 1 || walksPerDay > 4) {
      throw ArgumentError('Walks per day must be between 1 and 4.');
    }
    final perWalk = rate ?? standardPerWalkRate;
    if (perWalk < 0) throw ArgumentError('Per-walk rate cannot be negative.');
    final total=walksPerDay*perWalk;
    if(!total.isFinite||total>0x1fffffffffffff)throw ArgumentError('Standard daily value exceeds supported amount.');
    return total;
  }

  /// Returns the eligible discount, rounded to the nearest whole rupee.
  /// Percentage is represented in basis points (1000 = 10%).
  static int discountAmount({
    required int originalAmount,
    int fixedAmount = 0,
    int percentageBasisPoints = 0,
    int maximumDiscount = 0,
  }) {
    if (originalAmount < 0 || fixedAmount < 0 ||
        percentageBasisPoints < 0 || percentageBasisPoints > 10000 ||
        maximumDiscount < 0) {
      throw ArgumentError('Invalid discount configuration.');
    }
    final percentage = ((BigInt.from(originalAmount) * BigInt.from(percentageBasisPoints) + BigInt.from(5000)) ~/ BigInt.from(10000)).toInt();
    final configured = fixedAmount > percentage ? fixedAmount : percentage;
    final capped = maximumDiscount > 0 && configured > maximumDiscount
        ? maximumDiscount
        : configured;
    return capped > originalAmount ? originalAmount : capped;
  }

  static Map<String, int> monthlyBill({
    required String planId,
    int? publishedPrice,
    int sundayAddon = 0,
    int discount = 0,
  }) {
    final planPrice = publishedPrice ?? monthlyPublishedPrice(planId);
    if (planPrice < 0 || sundayAddon < 0 || discount < 0 ||
        discount > planPrice + sundayAddon) {
      throw ArgumentError('Invalid monthly bill amounts.');
    }
    final finalBill = planPrice + sundayAddon - discount;
    if(finalBill>0x1fffffffffffff)throw ArgumentError('Monthly bill exceeds supported amount.');
    return {
      'planPrice': planPrice,
      'sundayAddon': sundayAddon,
      'discount': discount,
      'finalBill': finalBill,
    };
  }

  /// Counts inclusive calendar days, excluding unique declared holiday dates.
  /// Sundays are intentionally retained as billable temporary service days.
  static int temporaryBillableDays({
    required DateTime startDate,
    required DateTime endDate,
    Iterable<DateTime> additionalHolidays = const [],
  }) {
    final start = _dateOnly(startDate);
    final end = _dateOnly(endDate);
    if (end.isBefore(start)) {
      throw ArgumentError('End date cannot be before start date.');
    }
    final holidays = additionalHolidays.map(_dateKey).toSet();
    var count = 0;
    for (var day = start; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
      if (!holidays.contains(_dateKey(day))) count++;
    }
    return count;
  }

  static int temporaryBill({
    required int billableDays,
    required String planId,
    int? dailyPackagePrice,
    int discount = 0,
  }) {
    final daily = dailyPackagePrice ?? temporaryDailyPrice(planId);
    if (billableDays < 0 || daily < 0 || discount < 0) {
      throw ArgumentError('Invalid temporary bill amounts.');
    }
    final gross = billableDays * daily;
    if(!gross.isFinite||gross>0x1fffffffffffff)throw ArgumentError('Temporary bill exceeds supported amount.');
    if (discount > gross) throw ArgumentError('Discount exceeds temporary bill.');
    return gross - discount;
  }

  /// Returns the calendar date for an anchor day in a given month.
  /// Missing dates (for example, the 31st in February) fall back to month end.
  static DateTime cycleDate({
    required int anchorDay,
    required int year,
    required int month,
  }) {
    if (anchorDay < 1 || anchorDay > 31 || month < 1 || month > 12) {
      throw ArgumentError('Invalid billing-cycle anchor.');
    }
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, anchorDay > lastDay ? lastDay : anchorDay);
  }

  /// Finds the next cycle date strictly after [afterDate], anchored to the
  /// original joining day rather than the previous month's fallback date.
  static DateTime nextBillingDate({
    required DateTime joiningDate,
    required DateTime afterDate,
  }) {
    final anchor = joiningDate.day;
    var candidate = cycleDate(
      anchorDay: anchor,
      year: afterDate.year,
      month: afterDate.month,
    );
    if (!candidate.isAfter(_dateOnly(afterDate))) {
      final nextMonth = DateTime(afterDate.year, afterDate.month + 1, 1);
      candidate = cycleDate(
        anchorDay: anchor,
        year: nextMonth.year,
        month: nextMonth.month,
      );
    }
    if (candidate.isBefore(_dateOnly(joiningDate))) {
      return _dateOnly(joiningDate);
    }
    return candidate;
  }

  static bool isValidBillingStatus(String value) => billingStatuses.contains(value);
  static bool isValidPaymentStatus(String value) => paymentStatuses.contains(value);

  static String paymentStatusFor({
    required int billAmount,
    required int receivedAmount,
    int refundedAmount = 0,
  }) {
    if (billAmount < 0 || receivedAmount < 0 || refundedAmount < 0) {
      throw ArgumentError('Billing totals cannot be negative.');
    }
    if (refundedAmount >= billAmount && billAmount > 0) return 'refunded';
    if (refundedAmount > 0) return 'partially_refunded';
    if (receivedAmount > billAmount) return 'overpaid_review';
    if (receivedAmount == 0) return 'unpaid';
    if (receivedAmount < billAmount) return 'partially_paid';
    return 'paid';
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static String _dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
