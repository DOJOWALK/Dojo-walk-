import '../services/cloud_sync_service.dart';
import 'app_data.dart';
import 'billing_engine.dart';
import 'finance_data.dart';

/// Application data gateway.
///
/// Screens and app lifecycle code should use this facade for coordinated
/// business-data loading, restore, sync, and status operations. Domain stores
/// remain responsible for their existing mutation rules and Cloud write queues.
class AppRepository {
  AppRepository._();

  static final AppRepository instance = AppRepository._();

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
    await store.saveBookingBundle(booking, payment: payment);
    if (payment != null) FinanceData.notifyExternalCloudWrite();
  }

  Future<void> setCustomerActive(
    AppData store, String customerId, bool active,
  ) => store.setCustomerActive(customerId, active);

  Future<void> replaceBookingBundle(
    AppData store, String oldBookingId, WalkBooking replacement,
  ) => store.replaceBookingBundle(oldBookingId, replacement);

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
        month: month ?? DateTime.now(),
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
        month: month ?? DateTime.now(),
      );

  // Finance reads and mutations are routed through this facade while
  // FinanceData continues to own its observable state and Cloud persistence.
  Future<void> loadFinance(FinanceData store) => store.load();

  // Finance mutations are routed through this facade while FinanceData
  // continues to own its persistence and reconciliation implementation.
  Future<void> addPayment(FinanceData store, FinanceEntry entry) =>
      store.addPayment(entry);

  Future<void> addExpense(FinanceData store, FinanceEntry entry) =>
      store.addExpense(entry);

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
