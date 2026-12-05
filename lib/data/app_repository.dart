import 'package:shared_preferences/shared_preferences.dart';

import '../services/cloud_sync_service.dart';
import 'app_data.dart';
import 'customer_booking_engine.dart';
import 'billing_engine.dart';
import 'walk_analytics_engine.dart';
import 'walk_status_engine.dart';
import 'finance_data.dart';
import '../utils/business_time.dart';
import '../services/auth_service.dart';
/// Application data gateway.
///
/// Screens and app lifecycle code should use this facade for coordinated
/// business-data loading, restore, sync, and status operations. Domain stores
/// remain responsible for their existing mutation rules and Cloud write queues.
class BookingListEntry {
  const BookingListEntry({required this.booking, required this.customer});
  final WalkBooking booking;
  final WalkCustomer? customer;
}

class CustomerFinanceBalance {
  const CustomerFinanceBalance({
    required this.customer,
    required this.charge,
    required this.received,
    required this.due,
  });

  final WalkCustomer customer;
  final int charge;
  final int received;
  final int due;
}

class CustomerFinanceSummary {
  const CustomerFinanceSummary({
    required this.rows,
    required this.totalCharge,
    required this.totalReceived,
    required this.totalDue,
    required this.totalCredit,
  });

  final List<CustomerFinanceBalance> rows;
  final int totalCharge;
  final int totalReceived;
  final int totalDue;
  final int totalCredit;
}

class AppRepository {
  AppRepository._();

  static final AppRepository instance = AppRepository._();

  static const String defaultOwnerProfileName = 'Bapan Rajbanshi';
  static const String _ownerProfileNameKey = 'dojo_walk_owner_profile_name_v1';

  Future<String> loadOwnerProfileName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_ownerProfileNameKey) ?? defaultOwnerProfileName;
  }

  Future<void> saveOwnerProfileName(String value) async {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('Owner profile name is required.');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ownerProfileNameKey, normalized);
  }

  void _validatePaymentMap(Map<String, dynamic> payment) {
    final rawAmount = payment['amount'];
    if (rawAmount is! num ||
        !rawAmount.isFinite ||
        rawAmount != rawAmount.toInt() ||
        rawAmount > 9007199254740991) {
      throw ArgumentError('Finance amount must be a positive whole number.');
    }
    BillingEngine.validateFinanceEntry(
      id: payment['id']?.toString() ?? '',
      title: payment['title']?.toString() ?? '',
      amount: rawAmount.toInt(),
      isPayment: true,
      paymentMethod: payment['paymentMethod']?.toString() ?? 'cash',
      paymentStatus: payment['paymentStatus']?.toString() ?? 'advance',
    );
  }

  /// Creates a new customer, first booking, bill, billing profile and any
  /// actually received initial payment in the Worker-owned atomic D1 batch.
  /// Published pricing is resolved by walk count and duration; client prices
  /// are never sent as billing authority.
  Future<Map<String, dynamic>> createCustomerOnboardingBundle(
    AppData store,
    WalkCustomer customer, {
    required WalkBooking booking,
    int initialPaymentAmount = 0,
    String initialPaymentMethod = 'cash',
    String couponCode = '',
    String discountConfigId = '',
    String paymentReference = '',
  }) async {
    if (!AuthService.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। डेटा सेव नहीं किया गया।');
    }
    CustomerBookingEngine.validateCustomer(
      name: customer.name, phone: customer.phone,
      flat: customer.addressFlat, society: customer.addressSociety,
      area: customer.addressArea, city: customer.addressCity,
      pin: customer.addressPin,
      petNames: customer.customerPets.map((pet) => pet.name),
    );
    if (booking.customerId != customer.id) {
      throw ArgumentError('Booking customer does not match the customer record.');
    }
    CustomerBookingEngine.validateBooking(
      customerId: booking.customerId, bookingId: booking.id,
      fee: booking.fee, days: booking.days, time: booking.time,
      eveningTime: booking.eveningTime, walkSession: booking.walkSession,
      durationMinutes: booking.durationMinutes, customTimes: booking.customTimes,
    );
    if (initialPaymentAmount < 0 ||
        !const {'cash', 'upi'}.contains(initialPaymentMethod)) {
      throw ArgumentError('Initial payment details are invalid.');
    }
    if (couponCode.trim().isNotEmpty && discountConfigId.trim().isNotEmpty) {
      throw ArgumentError('Coupon और Discount एक साथ लागू नहीं हो सकते।');
    }

    String dateKey(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    final start = DateTime(booking.startDate.year, booking.startDate.month, booking.startDate.day);
    late final DateTime end;
    if (booking.billingPlan == 'temporary') {
      if (booking.endDate == null) {
        throw ArgumentError('Temporary booking end date is required.');
      }
      end = DateTime(booking.endDate!.year, booking.endDate!.month, booking.endDate!.day);
      if (end.isBefore(start)) throw ArgumentError('Temporary booking dates are invalid.');
    } else {
      final nextMonth = DateTime(start.year, start.month + 1, 1);
      final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
      final renewal = DateTime(nextMonth.year, nextMonth.month, start.day.clamp(1, lastDay).toInt());
      end = renewal.subtract(const Duration(days: 1));
    }

    final bookingType = booking.billingPlan == 'temporary' ? 'temporary' : 'monthly';
    final pricingResponse = await AuthService.instance.getAuthenticatedJson('/v1/pricing');
    final versions = (pricingResponse['versions'] as List? ?? const [])
        .whereType<Map>().map((item) => Map<String, dynamic>.from(item))
        .where((item) => item['pricing_scope'] == bookingType &&
            ['published', 'scheduled'].contains(item['status']) &&
            DateTime.tryParse(item['effective_at']?.toString() ?? '') != null &&
            !DateTime.parse(item['effective_at'].toString()).isAfter(BusinessTime.now()))
        .toList();
    versions.sort((a, b) {
      final byDate = DateTime.parse(b['effective_at'].toString())
          .compareTo(DateTime.parse(a['effective_at'].toString()));
      if (byDate != 0) return byDate;
      return ((b['version_number'] as num?)?.toInt() ?? 0)
          .compareTo((a['version_number'] as num?)?.toInt() ?? 0);
    });
    Map<String, dynamic>? selectedVersion;
    Map<String, dynamic>? selectedPlan;
    for (final version in versions) {
      final applies = version['appliesTo'] is Map
          ? Map<String, dynamic>.from(version['appliesTo'] as Map)
          : <String, dynamic>{};
      final scope = applies['customers']?.toString() ?? 'future_date';
      final eligible = scope == 'future_date' || scope == 'new_only' ||
          (scope == 'selected_customers' &&
           (applies['customerIds'] as List? ?? const []).contains(customer.id));
      if (!eligible) continue;
      final payload = version['payload'] is Map
          ? Map<String, dynamic>.from(version['payload'] as Map)
          : <String, dynamic>{};
      final walksPerDay = switch (booking.billingPlan) {
        'monthly_once' => 1,
        'monthly_both' => 2,
        'monthly_triple' => 3,
        'monthly_quad' => 4,
        _ => booking.customTimes.length >= 3
            ? booking.customTimes.length
            : booking.walkSession == 'both' ? 2 : 1,
      };
      final candidates = (payload['plans'] as List? ?? const [])
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item))
          .where((plan) => plan['active'] != false &&
              (plan['walksPerDay'] as num?)?.toInt() == walksPerDay &&
              (plan['walkDurationMinutes'] as num?)?.toInt() == booking.durationMinutes)
          .toList();
      if (candidates.length == 1) {
        selectedVersion = version;
        selectedPlan = candidates.single;
        break;
      }
      if (candidates.length > 1) {
        throw StateError('Published pricing has multiple matching plans; resolve the plan configuration first.');
      }
    }
    if (selectedVersion == null || selectedPlan == null) {
      throw StateError('No effective published $bookingType plan matches this booking’s walk count and duration. Configure and publish Pricing & Plans first.');
    }

    final now = BusinessTime.now();
    final payment = initialPaymentAmount > 0 ? <String, dynamic>{
      'id': 'initial-payment-${booking.id}',
      'idempotencyKey': 'payment:${booking.id}:initial',
      'amount': initialPaymentAmount,
      'paymentMethod': initialPaymentMethod,
      'cashAmount': initialPaymentMethod == 'cash' ? initialPaymentAmount : 0,
      'upiAmount': initialPaymentMethod == 'upi' ? initialPaymentAmount : 0,
      'paidAt': now.toIso8601String(),
      if (initialPaymentMethod == 'upi' && paymentReference.trim().isNotEmpty) 'reference': paymentReference.trim(),
    } : null;
    final response = await AuthService.instance.postAuthenticatedJson(
      '/v1/billing/bills',
      {
        'customerId': customer.id,
        'bookingId': booking.id,
        'bookingType': bookingType,
        'pricingVersionId': selectedVersion['id'],
        'planId': selectedPlan['id'],
        'billingPeriodStart': dateKey(start),
        'billingPeriodEnd': dateKey(end),
        'sundayAddonSelected': bookingType == 'monthly' && customer.sundaySession != 'off',
        if (couponCode.trim().isNotEmpty) 'couponCode': couponCode.trim().toUpperCase(),
        if (discountConfigId.trim().isNotEmpty) 'discountConfigId': discountConfigId.trim(),
        'idempotencyKey': 'onboarding:${booking.id}:${dateKey(start)}:${dateKey(end)}',
        'onboardingBundle': {
          'customer': customer.toJson(),
          'booking': booking.toJson(),
        },
        if (payment != null) 'initialPayment': payment,
      },
    );
    // The bill API has already committed the complete bundle atomically.
    // Refresh local state from Cloud; a refresh failure must not misreport the
    // committed onboarding as failed or trigger a second legacy payment write.
    try {
      await store.load();
    } catch (_) {}
    return response;
  }

  /// Creates a new booking for an already-saved customer and its first bill
  /// in one Worker/D1 transaction. The quote must come from /v1/billing/quotes.
  Future<Map<String, dynamic>> createExistingCustomerBookingBillBundle(
    AppData store,
    WalkCustomer customer, {
    required WalkBooking booking,
    required String bookingType,
    required String pricingVersionId,
    required String planId,
    required DateTime billingPeriodStart,
    required DateTime billingPeriodEnd,
    int initialPaymentAmount = 0,
    String initialPaymentMethod = 'cash',
    String paymentReference = '',
    String couponCode = '',
    bool sundayAddonSelected = false,
    String? sundayAddonVersionId,
    int? expectedFinalAmount,
  }) async {
    if (!AuthService.instance.isConfigured) {
      throw Exception('Cloud Server उपलब्ध नहीं है। डेटा सेव नहीं किया गया।');
    }
    if (booking.customerId != customer.id ||
        !['monthly', 'temporary'].contains(bookingType) ||
        (bookingType == 'temporary' && booking.endDate == null) ||
        billingPeriodEnd.isBefore(billingPeriodStart)) {
      throw ArgumentError('Booking billing details are invalid.');
    }
    CustomerBookingEngine.validateBooking(
      customerId: booking.customerId, bookingId: booking.id,
      fee: booking.fee, days: booking.days, time: booking.time,
      eveningTime: booking.eveningTime, walkSession: booking.walkSession,
      durationMinutes: booking.durationMinutes, customTimes: booking.customTimes,
    );
    if (initialPaymentAmount < 0 ||
        !const {'cash', 'upi'}.contains(initialPaymentMethod)) {
      throw ArgumentError('Initial payment details are invalid.');
    }
    String dateKey(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    final payment = initialPaymentAmount > 0 ? <String, dynamic>{
      'id': 'initial-payment-${booking.id}',
      'idempotencyKey': 'payment:${booking.id}:initial',
      'amount': initialPaymentAmount,
      'paymentMethod': initialPaymentMethod,
      'cashAmount': initialPaymentMethod == 'cash' ? initialPaymentAmount : 0,
      'upiAmount': initialPaymentMethod == 'upi' ? initialPaymentAmount : 0,
      'paidAt': (booking.createdAt ?? BusinessTime.now()).toIso8601String(),
      if (initialPaymentMethod == 'upi' && paymentReference.trim().isNotEmpty)
        'reference': paymentReference.trim(),
    } : null;
    final response = await AuthService.instance.postAuthenticatedJson(
      '/v1/billing/bills',
      {
        'customerId': customer.id,
        'bookingId': booking.id,
        'bookingType': bookingType,
        'pricingVersionId': pricingVersionId,
        'planId': planId,
        'billingPeriodStart': dateKey(billingPeriodStart),
        'billingPeriodEnd': dateKey(billingPeriodEnd),
        if (bookingType == 'monthly') 'sundayAddonSelected': sundayAddonSelected,
        if (bookingType == 'monthly' && sundayAddonSelected && sundayAddonVersionId != null)
          'sundayAddonVersionId': sundayAddonVersionId,
        if (expectedFinalAmount != null) 'expectedFinalAmount': expectedFinalAmount,
        'idempotencyKey': 'booking-bill:${booking.id}:${dateKey(billingPeriodStart)}:${dateKey(billingPeriodEnd)}',
        if (couponCode.trim().isNotEmpty) 'couponCode': couponCode.trim(),
        'onboardingBundle': {
          'customer': customer.toJson(),
          'booking': booking.toJson(),
        },
        if (payment != null) 'initialPayment': payment,
      },
    );
    try {
      await store.load();
    } catch (_) {
      // The Worker transaction is already committed; do not retry the bill.
    }
    return response;
  }

  // Customer and booking writes remain implemented by AppData so existing
  // validation, reconciliation, notifications, and Cloud queues stay intact.
  Future<void> saveCustomer(AppData store, WalkCustomer customer) =>
      store.saveCustomer(customer);

  Future<void> saveCustomerBundle(
    AppData store,
    WalkCustomer customer, {
    WalkBooking? booking,
    Map<String, dynamic>? payment,
  }) async {
    if (payment != null) _validatePaymentMap(payment);
    await store.saveCustomerBundle(customer, booking: booking, payment: payment);
    if (payment != null) FinanceData.notifyExternalCloudWrite();
  }

  Future<void> saveBooking(AppData store, WalkBooking booking) =>
      store.saveBooking(booking);

  Future<void> saveBookingBundle(
    AppData store,
    WalkBooking booking, {
    Map<String, dynamic>? payment,
  }) async {
    if (payment != null) _validatePaymentMap(payment);
    await store.saveBookingBundle(booking, payment: payment);
    if (payment != null) FinanceData.notifyExternalCloudWrite();
  }

  Future<void> setCustomerActive(
    AppData store, String customerId, bool active,
  ) => store.setCustomerActive(customerId, active);

  Future<void> replaceBookingBundle(
    AppData store, String oldBookingId, WalkBooking replacement,
  ) => store.replaceBookingBundle(oldBookingId, replacement);

  Future<void> cancelBooking(
    AppData store, String bookingId, {required String reason},
  ) => store.cancelBooking(bookingId, reason: reason);

  Future<void> closeBooking(
    AppData store, String bookingId, {String reason = ''},
  ) => store.closeBooking(bookingId, reason: reason);

  // Walk lifecycle operations use the same domain rules as AppData.
  Future<void> markCustomerUnavailable(
    AppData store, WalkCustomer customer, DateTime scheduledAt, String reason,
  ) => store.markCustomerUnavailable(customer, scheduledAt, reason);

  Future<DateTime> rescheduleWalk(
    AppData store, {
    required WalkCustomer customer,
    required DateTime sourceAt,
    required DateTime targetAt,
  }) => store.rescheduleWalk(
    customer: customer, sourceAt: sourceAt, targetAt: targetAt,
  );

  Future<void> changeScheduledWalkTime(
    AppData store, {
    required WalkCustomer customer,
    required DateTime scheduledAt,
    required DateTime newAt,
    required String reason,
  }) => store.changeScheduledWalkTime(
    customer: customer, scheduledAt: scheduledAt, newAt: newAt, reason: reason,
  );

  Future<void> markWalkMissed(
    AppData store, WalkCustomer customer, DateTime scheduledAt,
  ) => store.markWalkMissed(customer, scheduledAt);

  Future<void> startWalk(
    AppData store, WalkCustomer customer, DateTime scheduledAt,
  ) => store.startWalk(customer, scheduledAt);

  Future<void> finishWalk(AppData store, {String notes = ''}) =>
      store.finishWalk(notes: notes);

  Future<void> updateActiveWalkNotes(AppData store, String value) =>
      store.updateActiveWalkNotes(value);

  Future<void> updateActiveWalkReliefCount(
    AppData store, {required bool pee, required int delta}
  ) => store.updateActiveWalkReliefCount(pee: pee, delta: delta);

  int bookingCharge(AppData store, WalkBooking booking, {DateTime? month}) =>
      BillingEngine.bookingCharge(
        booking: booking,
        walks: store.walks,
        month: month ?? BusinessTime.now(),
      );

  int customerCharge(
    AppData store,
    WalkCustomer customer, {
    DateTime? month,
    List<WalkBooking>? bookings,
  }) => BillingEngine.customerCharge(
        customer: customer,
        bookings: bookings ?? store.bookings,
        walks: store.walks,
        month: month ?? BusinessTime.now(),
      );

  int bookingPaymentsReceived(
    AppData store,
    FinanceData finance,
    WalkBooking booking, {
    DateTime? month,
  }) => BillingEngine.bookingPaymentsReceived(
        booking: booking,
        bookings: store.bookings,
        payments: finance.payments,
        month: month ?? BusinessTime.now(),
      );

  int bookingDue(
    AppData store,
    FinanceData finance,
    WalkBooking booking, {
    DateTime? month,
  }) {
    final period = month ?? BusinessTime.now();
    final charge = bookingCharge(store, booking, month: period);
    final received = bookingPaymentsReceived(
      store, finance, booking, month: period,
    );
    return (charge - received).clamp(0, 1 << 31);
  }

  int customerPaymentsReceived(
    AppData store,
    FinanceData finance,
    String customerId, {
    DateTime? month,
  }) => BillingEngine.customerPaymentsReceived(
        customerId: customerId,
        customer: customerById(store, customerId),
        bookings: store.bookings,
        payments: finance.payments,
        month: month ?? BusinessTime.now(),
      );

  int allPaymentsReceived(FinanceData finance) =>
      BillingEngine.financeTotal(finance.payments);

  int allExpensesRecorded(FinanceData finance) =>
      BillingEngine.financeTotal(finance.expenses);

  int netFinanceBalance(FinanceData finance) =>
      allPaymentsReceived(finance) - allExpensesRecorded(finance);

  int paymentsReceivedForMonth(FinanceData finance, {DateTime? month}) {
    final period = month ?? BusinessTime.now();
    return BillingEngine.financeTotalForMonth(finance.payments, period);
  }

  int expensesForMonth(FinanceData finance, {DateTime? month}) {
    final period = month ?? BusinessTime.now();
    return BillingEngine.financeTotalForMonth(finance.expenses, period);
  }

  List<FinanceEntry> paymentsForCustomer(
    FinanceData finance, {
    required String customerId,
    Set<String> bookingIds = const {},
  }) {
    final entries = finance.payments.where((entry) =>
      entry.customerId == customerId ||
      (entry.bookingId != null && bookingIds.contains(entry.bookingId))).toList();
    entries.sort((a, b) => b.date.compareTo(a.date));
    return entries;
  }

  List<FinanceEntry> paymentsForBooking(
    FinanceData finance,
    String bookingId,
  ) {
    final entries = finance.payments
        .where((entry) => entry.bookingId == bookingId)
        .toList();
    entries.sort((a, b) => b.date.compareTo(a.date));
    return entries;
  }


  // Customer and booking queries are centralized here so screens do not
  // reimplement filtering and ordering rules.
  WalkCustomer? customerById(AppData store, String customerId) {
    for (final customer in store.customers) {
      if (customer.id == customerId) return customer;
    }
    return null;
  }

  List<WalkCustomer> activeCustomers(AppData store) =>
      store.customers.where((customer) => customer.active).toList();

  /// Sorted unique pet-name suggestions shared by customer/booking forms.
  List<String> petNameSuggestions(
    AppData store, {
    String include = '',
  }) {
    final names = store.customers
        .expand((customer) => customer.customerPets.map((pet) => pet.name.trim()))
        .where((name) => name.isNotEmpty)
        .toSet();
    final current = include.trim();
    if (current.isNotEmpty) names.add(current);
    final result = names.toList()..sort();
    return result;
  }

  List<WalkCustomer> customersMatchingQuery(
    AppData store, {bool? active, String query = ''}
  ) {
    final normalized = query.trim().toLowerCase();
    final digits = normalized.replaceAll(RegExp(r'[^0-9]'), '');
    final result = store.customers.where((customer) {
      if (active != null && customer.active != active) return false;
      if (normalized.isEmpty) return true;
      return customer.name.trim().toLowerCase().contains(normalized) ||
        customer.customerPets.any((pet) =>
          pet.name.trim().toLowerCase().contains(normalized)) ||
        (digits.isNotEmpty &&
          customer.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits));
    }).toList();
    result.sort((a, b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  /// Returns booking rows in one canonical order with optional status/search filtering.
  List<BookingListEntry> bookingEntries(
    AppData store, {
    bool? isOpen,
    String query = '',
  }) {
    final normalized = query.trim().toLowerCase();
    final digits = normalized.replaceAll(RegExp(r'[^0-9]'), '');
    final rows = store.bookings.where((booking) {
      if (isOpen != null && booking.isOpen != isOpen) return false;
      if (normalized.isEmpty) return true;
      final customer = customerById(store, booking.customerId);
      if (customer == null) return false;
      return customer.name.toLowerCase().contains(normalized) ||
        customer.customerPets.any((pet) => pet.name.toLowerCase().contains(normalized)) ||
        (digits.isNotEmpty &&
          customer.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits));
    }).map((booking) => BookingListEntry(
      booking: booking,
      customer: customerById(store, booking.customerId),
    )).toList();
    rows.sort((a, b) => b.booking.startDate.compareTo(a.booking.startDate));
    return rows;
  }

  int openBookingCount(AppData store) =>
      store.bookings.where((booking) => booking.isOpen).length;

  bool hasOpenBookingForCustomer(AppData store, String customerId) =>
      bookingsForCustomer(store, customerId, openOnly: true).isNotEmpty;

  List<WalkBooking> bookingsForCustomer(
    AppData store, String customerId, {bool openOnly = false}
  ) {
    final result = store.bookings.where((booking) =>
      booking.customerId == customerId && (!openOnly || booking.isOpen)
    ).toList();
    result.sort((a, b) => b.startDate.compareTo(a.startDate));
    return result;
  }

  WalkBooking? bookingById(AppData store, String bookingId) {
    for (final booking in store.bookings) {
      if (booking.id == bookingId) return booking;
    }
    return null;
  }

  List<Map<String, dynamic>> makeUpWalksForBooking(
    AppData store, {required String customerId, required String bookingId}
  ) {
    final booking = store.bookings.where((item) =>
      item.id == bookingId && item.customerId == customerId
    ).toList();
    return booking.isEmpty ? const [] : booking.first.makeUpWalks;
  }

  List<WalkBooking> makeUpBookingsFor(
    AppData store, {required String customerId, required String parentBookingId}
  ) {
    final result = store.bookings.where((booking) =>
      booking.customerId == customerId &&
      booking.parentBookingId == parentBookingId
    ).toList();
    result.sort((a, b) => b.startDate.compareTo(a.startDate));
    return result;
  }

  List<WalkRecord> walkHistoryForCustomer(
    AppData store, String customerId, {bool ascending = false}
  ) {
    final result = store.walks.where((walk) => walk.customerId == customerId).toList();
    result.sort((a, b) => ascending
      ? a.startedAt.compareTo(b.startedAt)
      : b.startedAt.compareTo(a.startedAt));
    return result;
  }


  List<WalkRecord> walksForBookingAndMakeUps(
    AppData store, {
    required String customerId,
    required String bookingId,
    Set<String> makeUpBookingIds = const {},
  }) {
    final result = store.walks.where((walk) =>
      walk.customerId == customerId &&
      (walk.bookingId == bookingId || makeUpBookingIds.contains(walk.bookingId))
    ).toList();
    result.sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    return result;
  }

  WalkRecord? originalRescheduledWalkForMakeUp(
    AppData store, {
    required String customerId,
    required String bookingId,
    required DateTime makeUpAt,
  }) {
    for (final walk in store.walks) {
      final target = walk.rescheduledFor;
      if (walk.customerId == customerId &&
          walk.bookingId == bookingId &&
          walk.status == WalkStatusEngine.rescheduledStatus &&
          target != null &&
          BusinessTime.isSameDay(target, makeUpAt) &&
          target.hour == makeUpAt.hour &&
          target.minute == makeUpAt.minute) {
        return walk;
      }
    }
    return null;
  }

  /// Scheduled notification candidates share the same schedule source as app queries.
  List<({WalkCustomer customer, DateTime at})> notificationCandidates(
    AppData store, {int daysAhead = 7}
  ) => store.notificationCandidates(daysAhead: daysAhead);

  /// Missed notification records use the canonical persisted status semantics.
  List<WalkRecord> missedWalkRecords(AppData store) {
    final result = store.walks.where((walk) =>
      WalkStatusEngine.isMissed(walk.status)
    ).toList();
    result.sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    return result;
  }

  List<WalkRecord> importantWalkAlerts(AppData store) {
    final result = store.walks.where((walk) =>
      walk.status == WalkStatusEngine.missedStatus ||
      (walk.status == WalkStatusEngine.completedStatus &&
       WalkStatusEngine.isLate(walk.scheduledAt, walk.startedAt))
    ).toList();
    result.sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    return result;
  }

  List<WalkRecord> missedWalksOnDay(AppData store, DateTime day) {
    final result = store.walks.where((walk) =>
      WalkStatusEngine.isMissed(walk.status) &&
      BusinessTime.isSameDay(walk.scheduledAt, day)
    ).toList();
    result.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return result;
  }

  /// Canonical schedule query used by the dashboard and today's schedule.
  /// The optional previous-day window preserves walks that are still startable
  /// shortly after midnight according to the existing session deadline rules.
  List<({WalkCustomer customer, DateTime at})> scheduledWalks(
    AppData store, {
    int daysAhead = 1,
    bool includePreviousDayStartWindow = false,
    bool excludeExpired = true,
    DateTime? now,
  }) {
    final current = now ?? BusinessTime.now();
    final result = store.upcoming(
      daysAhead: daysAhead,
      includePreviousDayStartWindow: includePreviousDayStartWindow,
    ).where((item) =>
      !excludeExpired ||
      !WalkStatusEngine.isStartWindowExpired(item.at, current)
    ).toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  /// Canonical weekly schedule query for the walk-history calendar.
  List<({WalkCustomer customer, DateTime at})> scheduledWalksBetween(
    AppData store, {
    required DateTime startInclusive,
    required DateTime endExclusive,
    DateTime? now,
  }) {
    final current = now ?? BusinessTime.now();
    final result = store.upcoming(
      daysAhead: 370,
      includePreviousDayStartWindow: true,
    ).where((item) =>
      !WalkStatusEngine.isStartWindowExpired(item.at, current) &&
      !item.at.isBefore(startInclusive) &&
      item.at.isBefore(endExclusive)
    ).toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  /// Returns finished records for one calendar day in scheduled-time order.
  List<WalkRecord> walkRecordsOnDay(
    AppData store,
    DateTime day, {
    bool finishedOnly = true,
  }) {
    final start = BusinessTime.at(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    return walkRecordsScheduledBetween(
      store,
      startInclusive: start,
      endExclusive: end,
      finishedOnly: finishedOnly,
    );
  }

  /// Applies the history filter in one place so every history surface uses
  /// identical persisted status and legacy-unavailable semantics.
  List<WalkRecord> filterWalkHistoryRecords(
    Iterable<WalkRecord> records, {
    required String filter,
  }) => records.where((walk) {
    switch (filter) {
      case 'upcoming':
        return false;
      case WalkStatusEngine.completedStatus:
        return WalkStatusEngine.isCompleted(
          finishedAt: walk.finishedAt,
          status: walk.status,
          customerUnavailable: walk.customerUnavailable,
        );
      case WalkStatusEngine.missedStatus:
        return WalkStatusEngine.isMissed(walk.status);
      case 'unavailable':
        return WalkStatusEngine.isUnavailable(
          walk.customerUnavailable,
          walk.status,
        );
      default:
        return true;
    }
  }).toList();

  int completedWalksFinishedOnDay(AppData store, DateTime day) =>
      WalkAnalyticsEngine.completedWalks(store.walks).where((walk) =>
        walk.finishedAt != null &&
        BusinessTime.isSameDay(walk.finishedAt!, day)
      ).length;

  List<String> bookingIds(AppData store) =>
      store.bookings.map((booking) => booking.id).toList();

  List<String> customerIds(AppData store) =>
      store.customers.map((customer) => customer.id).toList();

  List<String> petIds(AppData store) => store.customers
      .expand((customer) => customer.customerPets.map((pet) => pet.id))
      .toList();

  bool hasBooking(AppData store, String bookingId) =>
      store.bookings.any((booking) => booking.id == bookingId);

  List<WalkRecord> walkRecordsScheduledBetween(
    AppData store, {
    required DateTime startInclusive,
    required DateTime endExclusive,
    bool finishedOnly = false,
  }) {
    final result = store.walks.where((walk) =>
      !walk.scheduledAt.isBefore(startInclusive) &&
      walk.scheduledAt.isBefore(endExclusive) &&
      (!finishedOnly || walk.finishedAt != null)
    ).toList();
    result.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return result;
  }

  // Walk history filtering and analytics have one shared implementation.
  List<WalkRecord> completedWalks(AppData store) =>
      WalkAnalyticsEngine.completedWalks(store.walks);

  List<WalkRecord> customerCompletedWalks(
    AppData store, {
    required String customerId,
    DateTime? startInclusive,
    DateTime? endExclusive,
    bool ascending = false,
  }) => WalkAnalyticsEngine.customerCompletedWalks(
        store.walks,
        customerId: customerId,
        startInclusive: startInclusive,
        endExclusive: endExclusive,
        ascending: ascending,
      );

  WalkAnalyticsSummary walkAnalyticsSummary(Iterable<WalkRecord> walks) =>
      WalkAnalyticsEngine.summarize(walks);

  int completedWalksOnDay(AppData store, DateTime day) =>
      WalkAnalyticsEngine.countOnDay(store.walks, day);

  int completedWalksInMonth(AppData store, DateTime month) =>
      WalkAnalyticsEngine.countInMonth(store.walks, month);

  CustomerFinanceSummary customerFinanceSummary(
    AppData store,
    FinanceData finance, {
    DateTime? month,
  }) {
    final rows = store.customers.map((customer) {
      final charge = customerCharge(store, customer, month: month);
      final received = customerPaymentsReceived(
        store, finance, customer.id, month: month,
      );
      return CustomerFinanceBalance(
        customer: customer,
        charge: charge,
        received: received,
        due: charge - received,
      );
    }).where((row) => row.charge != 0 || row.received != 0).toList()
      ..sort((a, b) => b.due.compareTo(a.due));

    return CustomerFinanceSummary(
      rows: rows,
      totalCharge: rows.fold<int>(0, (sum, row) => sum + row.charge),
      totalReceived: rows.fold<int>(0, (sum, row) => sum + row.received),
      totalDue: rows.fold<int>(
        0, (sum, row) => sum + (row.due > 0 ? row.due : 0),
      ),
      totalCredit: rows.fold<int>(
        0, (sum, row) => sum + (row.due < 0 ? -row.due : 0),
      ),
    );
  }

  int paymentsTotal(Iterable<FinanceEntry> entries) =>
      BillingEngine.financeTotal(entries);

  /// Refresh the Cloud-backed customer, booking, and walk store.
  Future<void> loadAppData(AppData store) => store.load();

  // Finance reads and mutations are routed through this facade while
  // FinanceData continues to own its observable state and Cloud persistence.
  Future<void> loadFinance(FinanceData store) => store.load();

  // Finance mutations are routed through this facade while FinanceData
  // continues to own its persistence and reconciliation implementation.
  Future<void> addPayment(FinanceData store, FinanceEntry entry) {
    BillingEngine.validateFinanceEntry(
      id: entry.id, title: entry.title, amount: entry.amount,
      isPayment: true,
      paymentMethod: entry.paymentMethod, paymentStatus: entry.paymentStatus,
    );
    return store.addPayment(entry);
  }

  Future<void> addExpense(FinanceData store, FinanceEntry entry) {
    BillingEngine.validateFinanceEntry(
      id: entry.id, title: entry.title, amount: entry.amount,
      isPayment: false,
    );
    return store.addExpense(entry);
  }

  bool isValidBookingPayment({
    required int amount,
    required int due,
    required String paymentStatus,
  }) => BillingEngine.isValidBookingPayment(
        amount: amount, due: due, paymentStatus: paymentStatus,
      );

  Future<void> deletePayment(FinanceData store, String id) =>
      store.deletePayment(id);

  Future<void> deleteExpense(FinanceData store, String id) =>
      store.deleteExpense(id);

  Future<Map<String, int>> loadCloudOnly(AppData appData) async {
    final financeData = FinanceData();
    try {
      return await CloudSyncService.instance.loadCloudOnly(
        appData,
        financeData,
      );
    } finally {
      financeData.dispose();
    }
  }

  Future<Map<String, int>> restoreMerge(AppData appData) async {
    return CloudSyncService.instance.restoreMerge(appData);
  }

  Future<CloudSyncSummary> syncAll(AppData appData) {
    return CloudSyncService.instance.syncAll(appData);
  }

  Future<Map<String, dynamic>> statusSnapshot(AppData appData) {
    return CloudSyncService.instance.statusSnapshot(appData);
  }
}
