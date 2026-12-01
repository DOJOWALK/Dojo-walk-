import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/finance_data.dart';
import '../data/app_data.dart';

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> with SingleTickerProviderStateMixin {
  late final TabController tabs;
  final FinanceData data = FinanceData();
  final AppData appData = AppData();
  String selectedCustomerId = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    tabs = TabController(length: 2, vsync: this);
    Future.wait([data.load(), appData.load()]).then((_) { if (mounted) setState(() => loading = false); });
  }

  @override
  void dispose() {
    tabs.dispose();
    data.dispose();
    appData.dispose();
    super.dispose();
  }

  Future<void> _addEntry(bool payment) async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final title = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    selectedCustomerId = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(payment ? (hi ? 'पेमेंट जोड़ें' : 'Add payment') : (hi ? 'खर्च जोड़ें' : 'Add expense')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (payment) DropdownButtonFormField<String>(
            value: selectedCustomerId,
            isExpanded: true,
            decoration: InputDecoration(labelText: hi ? 'ग्राहक चुनें' : 'Select customer'),
            items: [DropdownMenuItem(value: '', child: Text(hi ? 'बिना लिंक की एंट्री' : 'Unlinked payment')), ...appData.customers.map((customer) => DropdownMenuItem(value: customer.id, child: Text('${customer.name} • ${customer.petName}')))],
            onChanged: (value) { selectedCustomerId = value ?? ''; final match = appData.customers.where((item) => item.id == selectedCustomerId); if (match.isNotEmpty) title.text = match.first.name; },
          ),
          TextField(controller: title, textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: payment ? (hi ? 'ग्राहक का नाम' : 'Customer name') : (hi ? 'खर्च का नाम' : 'Expense title'))),
          TextField(controller: amount, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: hi ? 'राशि (₹)' : 'Amount (₹)')),
          TextField(controller: note, decoration: InputDecoration(labelText: hi ? 'नोट (वैकल्पिक)' : 'Note (optional)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hi ? 'सेव करें' : 'Save')),
        ],
      ),
    );
    final value = int.tryParse(amount.text.trim());
    if (ok == true && title.text.trim().isNotEmpty && value != null && value > 0) {
      final entry = FinanceEntry(
        id: 'finance-${DateTime.now().microsecondsSinceEpoch}',
        title: title.text.trim(),
        amount: value,
        date: DateTime.now(),
        note: note.text.trim(),
        customerId: payment && selectedCustomerId.isNotEmpty ? selectedCustomerId : null,
        bookingId: payment && selectedCustomerId.isNotEmpty ? (appData.bookings.where((b) => b.customerId == selectedCustomerId && b.isOpen).isNotEmpty ? appData.bookings.lastWhere((b) => b.customerId == selectedCustomerId && b.isOpen).id : null) : null,
      );
      if (payment) {
        await data.addPayment(entry);
      } else {
        await data.addExpense(entry);
      }
    }
    title.dispose();
    amount.dispose();
    note.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
            animation: data,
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
                  leading: const Icon(Icons.account_balance, color: Color(0xFFF47B20)),
                  title: Text(hi ? 'बाकी रकम घटाने से पहले का अंतर' : 'Net balance before outstanding dues'),
                  trailing: Text('₹${data.totalPayments - data.totalExpenses}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              Expanded(child: TabBarView(controller: tabs, children: [
                _entries(data.payments, hi, true),
                _entries(data.expenses, hi, false),
              ])),
            ]),
          ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFFF47B20),
        foregroundColor: Colors.white,
        onPressed: () => _addEntry(tabs.index == 0),
        icon: const Icon(Icons.add),
        label: Text(hi ? 'एंट्री जोड़ें' : 'Add entry'),
      ),
    );
  }

  Widget _totalCard(String title, int amount, IconData icon) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: const Color(0xFFF47B20)),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 3),
        Text('₹$amount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ]),
    ),
  );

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
            child: Icon(payment ? Icons.payments_outlined : Icons.receipt_long_outlined, color: const Color(0xFFF47B20)),
          ),
          title: Text(entry.title),
          subtitle: Text('${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}${entry.note.isEmpty ? '' : ' • ${entry.note}'}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('₹${entry.amount}', style: const TextStyle(fontWeight: FontWeight.w800)),
            if (payment) IconButton(
              tooltip: hi ? 'रसीद शेयर करें' : 'Share receipt',
              icon: const Icon(Icons.share_outlined, color: Color(0xFFF47B20)),
              onPressed: () => Share.share(
                hi
                  ? 'DOJO WALK – पेमेंट रसीद\\nग्राहक: ${entry.title}\\nराशि: ₹${entry.amount}\\nतारीख: ${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}\\nनोट: ${entry.note.isEmpty ? '-' : entry.note}\\n\\nधन्यवाद!\\nDOJO WALK'
                  : 'DOJO WALK – PAYMENT RECEIPT\\nCustomer: ${entry.title}\\nAmount: ₹${entry.amount}\\nDate: ${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}\\nNote: ${entry.note.isEmpty ? '-' : entry.note}\\n\\nThank you!\\nDOJO WALK',
                subject: hi ? 'DOJO WALK पेमेंट रसीद' : 'DOJO WALK payment receipt',
              ),
            ),
          ]),
        ));
      },
    );
  }
}
