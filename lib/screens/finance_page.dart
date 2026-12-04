import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/finance_data.dart';
import '../data/app_data.dart';
import '../utils/numeric_ids.dart';

class FinancePage extends StatefulWidget {
  const FinancePage({super.key, required this.appData});
  final AppData appData;
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> with SingleTickerProviderStateMixin {
  late final TabController tabs;
  final FinanceData data = FinanceData();
  late final AppData appData = widget.appData;
  String selectedCustomerId = '';
  String selectedBookingId = '';
  String selectedPaymentMethod = 'cash';
  String selectedPaymentStatus = 'advance';
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    tabs = TabController(length: 2, vsync: this);
    tabs.addListener(_handleTabChanged);
    data.load().then((_) { if (mounted) setState(() { loading = false; loadError = null; }); }).catchError((error) { if (mounted) setState(() { loading = false; loadError = error.toString().replaceFirst('Exception: ', ''); }); });
  }

  @override
  void dispose() {
    tabs.removeListener(_handleTabChanged);
    tabs.dispose();
    data.dispose();
    super.dispose();
  }

  Future<void> _retryCloudFinance() async {
    setState(() { loading = true; loadError = null; });
    try {
      await data.load();
      if (mounted) setState(() => loading = false);
    } catch (error) {
      if (mounted) setState(() {
        loading = false;
        loadError = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _handleTabChanged() {
    if (mounted) setState(() {});
  }

  int _bookingDueThisMonth(WalkBooking booking) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final nextMonth = DateTime(now.year, now.month + 1);
    if (!booking.startDate.isBefore(nextMonth) ||
        (booking.closedAt != null && !booking.closedAt!.isAfter(monthStart))) return 0;
    final charge = booking.billingPlan == 'makeup' ? 0
        : booking.billingPlan == 'monthly_both' ? 2999
        : booking.billingPlan == 'monthly_once' ? 1999
        : booking.billingPlan == 'temporary'
            ? appData.walks.where((walk) => walk.bookingId == booking.id &&
                walk.finishedAt != null && !walk.customerUnavailable && walk.status != 'missed' && !walk.startedAt.isBefore(monthStart) &&
                walk.startedAt.isBefore(nextMonth)).length * 75
            : booking.fee;
    final customerBookings = appData.bookings.where((item) => item.customerId == booking.customerId).toList();
    final received = data.payments.where((entry) =>
        entry.date.year == now.year && entry.date.month == now.month &&
        (entry.bookingId == booking.id ||
         (customerBookings.length == 1 && entry.bookingId == null &&
          entry.customerId == booking.customerId)))
        .fold<int>(0, (sum, entry) => sum + entry.amount);
    return (charge - received).clamp(0, 1 << 31);
  }

  int _customerChargeThisMonth(WalkCustomer customer) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final nextMonth = DateTime(now.year, now.month + 1);
    final customerBookings = appData.bookings.where((b) => b.customerId == customer.id).toList();
    if (customerBookings.isEmpty) {
      if (!customer.active) return 0;
      if (customer.billingPlan == 'monthly_both') return 2999;
      if (customer.billingPlan == 'monthly_once') return 1999;
      if (customer.billingPlan == 'temporary') {
        return appData.walks.where((w) => w.customerId == customer.id &&
          w.finishedAt != null && !w.customerUnavailable && w.status != 'missed' && !w.startedAt.isBefore(monthStart) &&
          w.startedAt.isBefore(nextMonth)).length * 75;
      }
      return customer.fee;
    }
    var total = 0;
    for (final booking in customerBookings) {
      final beganBeforeMonthEnd = booking.startDate.isBefore(nextMonth);
      final notClosedBeforeMonth = booking.closedAt == null || booking.closedAt!.isAfter(monthStart);
      if (!beganBeforeMonthEnd || !notClosedBeforeMonth) continue;
      if (booking.billingPlan == 'makeup') continue;
      if (booking.billingPlan == 'monthly_both') total += 2999;
      else if (booking.billingPlan == 'monthly_once') total += 1999;
      else if (booking.billingPlan == 'temporary') {
        total += appData.walks.where((w) => w.customerId == customer.id &&
          w.bookingId == booking.id && w.finishedAt != null &&
          !w.startedAt.isBefore(monthStart) && w.startedAt.isBefore(nextMonth)).length * 75;
      } else {
        total += booking.fee;
      }
    }
    return total;
  }

  int _customerPaymentsThisMonth(String customerId) {
    final now = DateTime.now();
    final customerMatches = appData.customers.where((item) => item.id == customerId).toList();
    final customer = customerMatches.isEmpty ? null : customerMatches.first;
    final customerBookings = appData.bookings.where((booking) =>
      booking.customerId == customerId && booking.startDate.isBefore(DateTime(now.year, now.month + 1)) &&
      (booking.closedAt == null || booking.closedAt!.isAfter(DateTime(now.year, now.month)))).toList();
    final bookingIds = customerBookings.map((booking) => booking.id).toSet();
    return data.payments.where((entry) {
      if (entry.date.year != now.year || entry.date.month != now.month) return false;
      if (customerBookings.isNotEmpty) {
        return (entry.bookingId != null && bookingIds.contains(entry.bookingId)) ||
          (entry.bookingId == null && entry.customerId == customerId);
      }
      return entry.customerId == customerId ||
        (entry.customerId == null && customer != null && entry.title.trim().toLowerCase() == customer.name.trim().toLowerCase());
    }).fold(0, (sum, entry) => sum + entry.amount);
  }

  Widget _customerDuesCard(bool hi) {
    final rows = appData.customers.map((customer) {
      final charge = _customerChargeThisMonth(customer);
      final received = _customerPaymentsThisMonth(customer.id);
      return (customer: customer, charge: charge, received: received, due: charge - received);
    }).where((row) => row.charge != 0 || row.received != 0).toList()
      ..sort((a, b) => b.due.compareTo(a.due));
    final totalCharge = rows.fold<int>(0, (sum, row) => sum + row.charge);
    final totalReceived = rows.fold<int>(0, (sum, row) => sum + row.received);
    final totalDue = rows.fold<int>(0, (sum, row) => sum + (row.due > 0 ? row.due : 0));
    final totalCredit = rows.fold<int>(0, (sum, row) => sum + (row.due < 0 ? -row.due : 0));
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: ExpansionTile(
        leading: const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF475569)),
        title: Text(hi ? 'इस महीने की ग्राहक फीस और बाकी' : 'Customer charges & dues this month'),
        subtitle: Text('${hi ? 'फीस' : 'Charges'} ₹$totalCharge  •  ${hi ? 'मिला' : 'Received'} ₹$totalReceived  •  ${hi ? 'बाकी' : 'Due'} ₹$totalDue' +
          (totalCredit > 0 ? '  •  ${hi ? 'अग्रिम' : 'Credit'} ₹$totalCredit' : '')),
        children: rows.isEmpty
          ? [Padding(padding: const EdgeInsets.all(16), child: Text(hi ? 'अभी कोई ग्राहक फीस नहीं है' : 'No customer charges yet'))]
          : rows.map((row) => ListTile(
              dense: true,
              title: Text(row.customer.name),
              subtitle: Text('${hi ? 'फीस' : 'Charge'} ₹${row.charge} • ${hi ? 'मिला' : 'Paid'} ₹${row.received}'),
              trailing: Text(row.due > 0
                  ? '${hi ? 'बाकी' : 'Due'} ₹${row.due}'
                  : row.due < 0
                      ? '${hi ? 'अग्रिम' : 'Credit'} ₹${-row.due}'
                      : '${hi ? 'बाकी' : 'Due'} ₹0',
                style: TextStyle(fontWeight: FontWeight.w800,
                  color: row.due > 0 ? Colors.redAccent : Colors.green)),
            )).toList(),
      ),
    );
  }

  Future<void> _addEntry(bool payment) async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final title = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    selectedCustomerId = '';
    selectedBookingId = '';
    selectedPaymentMethod = 'cash';
    selectedPaymentStatus = 'advance';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(payment ? (hi ? 'पेमेंट जोड़ें' : 'Add payment') : (hi ? 'खर्च जोड़ें' : 'Add expense')),
        content: StatefulBuilder(builder: (context, refreshDialog) => SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (payment) DropdownButtonFormField<String>(
            value: selectedCustomerId,
            isExpanded: true,
            decoration: InputDecoration(labelText: hi ? 'ग्राहक चुनें' : 'Select customer'),
            items: [DropdownMenuItem(value: '', child: Text(hi ? 'बिना लिंक की एंट्री' : 'Unlinked payment')), ...appData.customers.map((customer) => DropdownMenuItem(value: customer.id, child: Text('${customer.name} • ${customer.petName}')))],
            onChanged: (value) {
              refreshDialog(() {
                selectedCustomerId = value ?? '';
                final match = appData.customers.where((item) => item.id == selectedCustomerId);
                if (match.isNotEmpty) {
                  title.text = match.first.name;
                  final open = appData.bookings.where((b) => b.customerId == selectedCustomerId && b.isOpen).toList()
                    ..sort((a, b) => b.startDate.compareTo(a.startDate));
                  selectedBookingId = open.isEmpty ? '' : open.first.id;
                } else {
                  selectedBookingId = '';
                }
              });
            },
          ),
          if (payment && selectedCustomerId.isNotEmpty) DropdownButtonFormField<String>(
            value: selectedBookingId,
            isExpanded: true,
            decoration: InputDecoration(labelText: hi ? 'Booking चुनें' : 'Select booking'),
            items: [
              if (!appData.bookings.any((b) => b.customerId == selectedCustomerId && b.isOpen))
                DropdownMenuItem(value: '', child: Text(hi ? 'चालू Booking नहीं है — ग्राहक से लिंक करें' : 'No active booking — link to customer')),
              ...appData.bookings.where((b) => b.customerId == selectedCustomerId && b.isOpen).map((booking) => DropdownMenuItem(
                value: booking.id,
                child: Text('${booking.billingPlan} • ${booking.startDate.day}/${booking.startDate.month}/${booking.startDate.year}'),
              )),
            ],
            onChanged: (value) => refreshDialog(() => selectedBookingId = value ?? ''),
          ),
          if (payment && selectedBookingId.isNotEmpty)
            Builder(builder: (context) {
              final booking = appData.bookings.firstWhere((item) => item.id == selectedBookingId);
              final due = _bookingDueThisMonth(booking);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    hi ? 'इस महीने बाकी रकम: ₹$due' : 'Remaining due this month: ₹$due',
                    style: TextStyle(fontWeight: FontWeight.w700,
                      color: due > 0 ? Colors.deepOrange : Colors.green),
                  ),
                ),
              );
            }),
          if (payment) DropdownButtonFormField<String>(
            value: selectedPaymentStatus,
            decoration: InputDecoration(labelText: hi ? 'पेमेंट स्थिति' : 'Payment status'),
            items: [
              DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance' : 'Advance')),
              DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid' : 'Paid')),
            ],
            onChanged: (value) => refreshDialog(() => selectedPaymentStatus = value ?? 'advance'),
          ),
          if (payment) DropdownButtonFormField<String>(
            value: selectedPaymentMethod,
            decoration: InputDecoration(labelText: hi ? 'पेमेंट का तरीका' : 'Payment method'),
            items: [
              DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
              DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI (मैन्युअल एंट्री)' : 'Online UPI (manual record)')),
            ],
            onChanged: (value) => refreshDialog(() => selectedPaymentMethod = value ?? 'cash'),
          ),
          TextField(controller: title, textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: payment ? (hi ? 'ग्राहक का नाम' : 'Customer name') : (hi ? 'खर्च का नाम' : 'Expense title'))),
          TextField(controller: amount, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: hi ? 'राशि (₹)' : 'Amount (₹)')),
          TextField(controller: note, decoration: InputDecoration(labelText: hi ? 'नोट (वैकल्पिक)' : 'Note (optional)')),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () {
            final entered = int.tryParse(amount.text.trim());
            if (title.text.trim().isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(payment
                  ? (hi ? 'ग्राहक का नाम दर्ज करें।' : 'Enter the customer name.')
                  : (hi ? 'खर्च का नाम दर्ज करें।' : 'Enter an expense title.'))));
              return;
            }
            if (entered == null || entered <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(hi ? 'रकम ₹1 या उससे अधिक दर्ज करें।' : 'Enter an amount of ₹1 or more.')));
              return;
            }
            final hasActiveBooking = payment && selectedCustomerId.isNotEmpty &&
                appData.bookings.any((item) => item.customerId == selectedCustomerId && item.isOpen);
            if (hasActiveBooking && selectedBookingId.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(hi ? 'चालू Booking चुनना जरूरी है।' : 'Select an active booking to record this payment.')));
              return;
            }
            if (payment && selectedBookingId.isNotEmpty) {
              final matches = appData.bookings.where((item) => item.id == selectedBookingId);
              if (matches.isNotEmpty) {
                final due = _bookingDueThisMonth(matches.first);
                final invalid = due <= 0 || entered <= 0 ||
                    entered > due ||
                    (selectedPaymentStatus == 'advance' && entered >= due) ||
                    (selectedPaymentStatus == 'paid' && entered != due);
                if (invalid) {
                  final message = due <= 0
                      ? (hi ? 'इस Booking में इस महीने कोई बाकी रकम नहीं है।' : 'No amount is due for this booking this month.')
                      : selectedPaymentStatus == 'paid'
                          ? (hi ? 'Paid के लिए पूरी बाकी रकम ₹$due दर्ज करें।' : 'Enter the full remaining amount ₹$due to mark Paid.')
                          : (hi ? 'Advance बाकी रकम से कम होना चाहिए।' : 'Advance must be less than the remaining due.');
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
                  return;
                }
              }
            }
            Navigator.pop(dialogContext, true);
          }, child: Text(hi ? 'सेव करें' : 'Save')),
        ],
      ),
    );
    final value = int.tryParse(amount.text.trim());
    if (ok == true && title.text.trim().isNotEmpty && value != null && value > 0) {
      final entry = FinanceEntry(
        id: nextNumericId(6, [...data.payments.map((item) => item.id), ...data.expenses.map((item) => item.id)]),
        title: title.text.trim(),
        amount: value,
        date: DateTime.now(),
        note: note.text.trim(),
        customerId: payment && selectedCustomerId.isNotEmpty ? selectedCustomerId : null,
        bookingId: payment && selectedBookingId.isNotEmpty ? selectedBookingId : null,
        paymentMethod: payment ? selectedPaymentMethod : 'cash',
        paymentStatus: payment ? selectedPaymentStatus : 'advance',
      );
      try {
        if (payment) {
          await data.addPayment(entry);
        } else {
          await data.addExpense(entry);
        }
      } catch (error) {
        if (mounted) {
          final hi = Localizations.localeOf(context).languageCode == 'hi';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(hi
              ? 'Cloud से Save की पुष्टि नहीं मिली। सूची को दोबारा जाँचा जा रहा है।'
              : 'Cloud did not confirm the save. Refreshing the list to check whether it was accepted.'),
          ));
          // A timed-out request may already have committed. Refresh now so the
          // same payment/expense is visible before the user attempts another entry.
          try { await data.load(); } catch (_) {}
        }
      }
    }
    title.dispose();
    amount.dispose();
    note.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading || loadError != null) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      return Scaffold(
        appBar: AppBar(title: Text(hi ? 'फाइनेंस' : 'Finance')),
        body: Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (loading) const CircularProgressIndicator()
            else const Icon(Icons.cloud_off, size: 52, color: Color(0xFF475569)),
            const SizedBox(height: 16),
            Text(loading
              ? (hi ? 'Cloud से Finance डेटा लोड हो रहा है…' : 'Loading finance data from Cloud…')
              : (hi ? 'Finance डेटा Cloud से नहीं मिला।' : 'Could not load finance data from Cloud.'),
              textAlign: TextAlign.center),
            if (loadError != null) ...[
              const SizedBox(height: 8),
              Text(loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _retryCloudFinance,
                icon: const Icon(Icons.refresh), label: Text(hi ? 'दोबारा कोशिश करें' : 'Retry')),
            ],
          ]),
        )),
      );
    }

    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      appBar: AppBar(
        title: Text(hi ? 'पेमेंट और खर्च' : 'Payments & Expenses'),
        bottom: TabBar(controller: tabs, tabs: [
          Tab(text: hi ? 'पेमेंट' : 'Payments', icon: const Icon(Icons.account_balance_wallet_outlined)),
          Tab(text: hi ? 'खर्च' : 'Expenses', icon: const Icon(Icons.receipt_long_outlined)),
        ]),
      ),
      body: loading
        ? const Center(child: CircularProgressIndicator())
        : AnimatedBuilder(
            animation: Listenable.merge([data, appData]),
            builder: (context, _) => Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Row(children: [
                  Expanded(child: _totalCard(hi ? 'कुल पेमेंट' : 'Total payments', data.totalPayments, Icons.south_west)),
                  const SizedBox(width: 8),
                  Expanded(child: _totalCard(hi ? 'कुल खर्च' : 'Total expenses', data.totalExpenses, Icons.north_east)),
                ]),
              ),
              Card(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: ListTile(
                  leading: const Icon(Icons.account_balance, color: Color(0xFF475569)),
                  title: Text(hi ? 'बाकी रकम घटाने से पहले का अंतर' : 'Net balance before outstanding dues'),
                  trailing: Text('₹${data.totalPayments - data.totalExpenses}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              _customerDuesCard(hi),
              Expanded(child: TabBarView(controller: tabs, children: [
                Column(children: [
                  Card(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.info_outline, color: Color(0xFF475569)),
                      title: Text(hi
                        ? 'पेमेंट ग्राहक प्रोफाइल से दर्ज करें'
                        : 'Record payments from Customer Profile'),
                      subtitle: Text(hi
                        ? 'ग्राहक प्रोफाइल खोलें → Booking History → Advance / Paid दर्ज करें। यहाँ पेमेंट का हिसाब और रसीद मिलेगी।'
                        : 'Open Customer Profile → Booking History → Record Advance / Paid. Use this page to view payment history and share receipts.'),
                    ),
                  ),
                  Expanded(child: _entries(data.payments, hi, true)),
                ]),
                _entries(data.expenses, hi, false),
              ])),
            ]),
          ),
      floatingActionButton: tabs.index == 1
        ? FloatingActionButton.extended(
            backgroundColor: const Color(0xFFF47B20),
            foregroundColor: Colors.white,
            onPressed: () => _addEntry(false),
            icon: const Icon(Icons.add),
            label: Text(hi ? 'खर्च जोड़ें' : 'Add expense'),
          )
        : null,
    );
  }

  Widget _totalCard(String title, int amount, IconData icon) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: const Color(0xFF475569)),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 3),
        Text('₹$amount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ]),
    ),
  );

  Future<void> _deleteEntry(FinanceEntry entry, bool payment, bool hi) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'एंट्री Delete करें?' : 'Delete entry?'),
        content: Text(hi
          ? 'यह एंट्री Cloud से भी हटेगी। यह काम वापस नहीं किया जा सकता।'
          : 'This entry will also be deleted from Cloud. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hi ? 'Delete' : 'Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      if (payment) {
        await data.deletePayment(entry.id);
      } else {
        await data.deleteExpense(entry.id);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi
          ? 'Cloud से Delete की पुष्टि नहीं मिली। एंट्री अभी नहीं हटाई गई।'
          : 'Cloud did not confirm deletion. The entry has not been removed.'),
      ));
    }
  }

  Widget _entries(List<FinanceEntry> entries, bool hi, bool payment) {
    if (entries.isEmpty) {
      return Center(child: Text(payment
        ? (hi ? 'अभी कोई पेमेंट दर्ज नहीं है' : 'No payments recorded yet')
        : (hi ? 'अभी कोई खर्च दर्ज नहीं है' : 'No expenses recorded yet')));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return Card(child: ListTile(
          leading: CircleAvatar(
            backgroundColor: const Color(0x1FF47B20),
            child: Icon(payment ? Icons.payments_outlined : Icons.receipt_long_outlined, color: const Color(0xFF475569)),
          ),
          title: Text(entry.title),
          subtitle: Text('${payment && entry.bookingId != null ? 'Booking ID: ${entry.bookingId} • ' : ''}${payment && entry.customerId != null ? 'Customer ID: ${entry.customerId} • ' : ''}${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}${payment ? ' • ${entry.paymentStatus == 'paid' ? 'Paid' : 'Advance'}' : ''}${payment ? ' • ' + (entry.paymentMethod == 'upi' ? 'UPI' : 'Cash') : ''}${entry.note.isEmpty ? '' : ' • ${entry.note}'}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('₹${entry.amount}', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(
              tooltip: hi ? 'Cloud से Delete करें' : 'Delete from Cloud',
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: () => _deleteEntry(entry, payment, hi),
            ),
            if (payment) IconButton(
              tooltip: hi ? 'रसीद शेयर करें' : 'Share receipt',
              icon: const Icon(Icons.share_outlined, color: Color(0xFF475569)),
              onPressed: () => Share.share(
                hi
                  ? 'DOJO WALK – पेमेंट रसीद\nग्राहक: ${entry.title}\nपेमेंट स्थिति: ${entry.paymentStatus == 'paid' ? 'Paid' : 'Advance'}\nपेमेंट तरीका: ${entry.paymentMethod == 'upi' ? 'ऑनलाइन UPI' : 'कैश'}\nराशि: ₹${entry.amount}\nतारीख: ${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}\nनोट: ${entry.note.isEmpty ? '-' : entry.note}\n\nधन्यवाद!\nDOJO WALK'
                  : 'DOJO WALK – PAYMENT RECEIPT\nCustomer: ${entry.title}\nPayment status: ${entry.paymentStatus == 'paid' ? 'Paid' : 'Advance'}\nPayment mode: ${entry.paymentMethod == 'upi' ? 'Online UPI' : 'Cash'}\nAmount: ₹${entry.amount}\nDate: ${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}\nNote: ${entry.note.isEmpty ? '-' : entry.note}\n\nThank you!\nDOJO WALK',
                subject: hi ? 'DOJO WALK पेमेंट रसीद' : 'DOJO WALK payment receipt',
              ),
            ),
          ]),
        ));
      },
    );
  }
}
