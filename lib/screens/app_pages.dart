import 'dart:async';
import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';
import '../services/walk_gps_tracker.dart';
import 'reports_page.dart';
import 'calendar_page.dart';
import 'finance_page.dart';
import 'customer_profile_page.dart';
import 'walk_details_page.dart';
import 'backup_page.dart';
import 'notifications_page.dart';
const appOrange = Color(0xFFF47B20);

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.data, required this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final items = data.upcoming(daysAhead: 1);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(
        color: appOrange, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(hi ? 'नमस्ते! आपका दिन कैसा चल रहा है?' : 'Ready for a great walk?',
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(hi ? 'आज की वॉक और ग्राहकों का काम एक जगह मैनेज करें।' : 'Manage your walks and customers in one place.',
            style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 18),
          Text((hi ? 'सक्रिय ग्राहक: ' : 'Active customers: ') + data.customers.where((c) => c.active).length.toString(),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
          Text((hi ? 'पूरी वॉक: ' : 'Completed walks: ') + data.walks.length.toString(),
            style: const TextStyle(color: Colors.white)),
        ])),
      const SizedBox(height: 12),
      Card(child: ListTile(leading: const Icon(Icons.analytics_outlined, color: appOrange),
        title: Text(hi ? 'रिपोर्ट और विश्लेषण' : 'Reports & Analytics'),
        subtitle: Text(hi ? 'वॉक, दूरी और समय का सारांश' : 'Summary of walks, distance and time'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsPage(data: data))))),
      Card(child: ListTile(leading: const Icon(Icons.account_balance_wallet_outlined, color: appOrange),
        title: Text(hi ? 'पेमेंट और खर्च' : 'Payments & Expenses'),
        subtitle: Text(hi ? 'मिली हुई फीस और खर्च दर्ज करें' : 'Record received fees and expenses'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FinancePage())))),
      Card(child: ListTile(leading: const Icon(Icons.calendar_month, color: appOrange),
        title: Text(hi ? 'महीने का कैलेंडर' : 'Monthly calendar'),
        subtitle: Text(hi ? 'तारीख के अनुसार आगामी वॉक देखें' : 'View upcoming walks by date'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(data: data))))),
      Card(child: ListTile(leading: const Icon(Icons.backup_outlined, color: appOrange),
        title: Text(hi ? 'बैकअप और रीस्टोर' : 'Backup & Restore'),
        subtitle: Text(hi ? 'ग्राहक, वॉक और वित्तीय डेटा सुरक्षित रखें' : 'Export or restore app data'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BackupPage(data: data))))),
      Card(child: ListTile(leading: const Icon(Icons.notifications_none, color: appOrange),
        title: Text(hi ? 'नोटिफिकेशन' : 'Notifications'),
        subtitle: Text(hi ? 'आने वाली वॉक और हाल के अपडेट' : 'Upcoming walk reminders and recent updates'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsPage(data: data))))),
      const SizedBox(height: 22),
      Text(hi ? 'आज का शेड्यूल' : "Today's schedule", style: Theme.of(context).textTheme.titleLarge),
      if (data.activeWalk != null)
        Card(child: ListTile(leading: const Icon(Icons.directions_walk, color: Colors.green),
          title: Text(data.activeWalk!.petName), subtitle: Text(hi ? 'वॉक जारी है' : 'Walk in progress'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LiveWalkPage(data: data))))),
      if (items.isEmpty) _empty(hi ? 'आज कोई वॉक बाकी नहीं है' : 'No more walks scheduled today')
      else ...items.map((e) => _WalkTile(item: e, start: () => start(e.customer, e.at))),
    ]);
  }
}

class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key, required this.data});
  final AppData data;
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(backgroundColor: Colors.transparent,
      body: data.customers.isEmpty ? _empty(hi ? 'अभी कोई ग्राहक नहीं है' : 'No customers yet')
      : ListView(padding: const EdgeInsets.all(12), children: data.customers.map((c) => Card(
        child: ListTile(leading: const CircleAvatar(child: Icon(Icons.pets, color: appOrange)),
          title: Text(c.name), subtitle: Text(c.petName + ' • ' + c.phone),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerProfilePage(data: data, customer: c, onEdit: () => _edit(context, data, c)))),
          trailing: PopupMenuButton<String>(onSelected: (v) {
            if (v == 'edit') _edit(context, data, c);
            if (v == 'toggle') data.setCustomerActive(c.id, !c.active);
          }, itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(hi ? 'एडिट' : 'Edit')),
            PopupMenuItem(value: 'toggle', child: Text(c.active ? (hi ? 'सेवा रोकें' : 'Stop service') : (hi ? 'फिर शुरू करें' : 'Rejoin'))),
          ])))) .toList()),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: appOrange, foregroundColor: Colors.white,
        onPressed: () => openAddCustomerSearch(context, data), icon: const Icon(Icons.add),
        label: Text(hi ? 'ग्राहक जोड़ें' : 'Add customer')));
  }
}

class SchedulePage extends StatelessWidget {
  const SchedulePage({super.key, required this.data, required this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final items = data.upcoming();
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text(hi ? 'अगले 7 दिनों का शेड्यूल' : 'Next 7 days', style: Theme.of(context).textTheme.titleLarge),
      if (items.isEmpty) _empty(hi ? 'शेड्यूल बनाने के लिए ग्राहक जोड़ें' : 'Add customers to create a schedule'),
      ...items.map((e) => _WalkTile(item: e, start: () => start(e.customer, e.at))),
    ]);
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.data});
  final AppData data;
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    if (data.walks.isEmpty) return _empty(hi ? 'अभी कोई पूरी हुई वॉक नहीं है' : 'Completed walks will appear here');
    return ListView(padding: const EdgeInsets.all(12), children: data.walks.map((w) => Card(
      child: ListTile(leading: const Icon(Icons.check_circle, color: Colors.green),
        title: Text(w.petName + ' • ' + w.customerName),
        subtitle: Text(formatDateTime(w.startedAt) + ' • ' + (w.durationSeconds ~/ 60).toString() + ' min'),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: w)))))).toList());
  }
}

class LiveWalkPage extends StatefulWidget {
  const LiveWalkPage({super.key, required this.data});
  final AppData data;
  @override
  State<LiveWalkPage> createState() => _LiveWalkPageState();
}
class _LiveWalkPageState extends State<LiveWalkPage> {
  Timer? timer;
  final notes = TextEditingController();
  String gpsStatus = 'GPS status not checked';
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    notes.text = widget.data.activeWalk?.notes ?? '';
    _startGps();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _startGps() async {
    final started = await WalkGpsTracker.instance.start(widget.data);
    if (!mounted) return;
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    setState(() {
      gpsStatus = started
          ? (hi ? 'GPS ट्रैकिंग शुरू है। Android की स्थायी notification दिखनी चाहिए।' : 'GPS tracking started. The Android ongoing notification should be visible.')
          : (hi ? 'GPS शुरू नहीं हुआ। Location चालू करें और ऐप को Location permission दें।' : 'GPS did not start. Turn on Location and grant the app location permission.');
    });
  }
  Future<void> _confirmFinish() async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'वॉक पूरी करें?' : 'Finish this walk?'),
        content: Text(hi
            ? 'वॉक का समय, दूरी और GPS रूट हिस्ट्री में सेव हो जाएगा।'
            : 'The walk time, distance and GPS route will be saved to History.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(hi ? 'वापस जाएँ' : 'Keep walking'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hi ? 'हाँ, पूरी करें' : 'Finish walk'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _finishing) return;

    setState(() => _finishing = true);
    try {
      await WalkGpsTracker.instance.stop();
      await widget.data.finishWalk(notes: notes.text.trim());
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _finishing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi
            ? 'वॉक सेव नहीं हुई। दोबारा कोशिश करें।'
            : 'The walk could not be saved. Please try again.'),
      ));
      await _startGps();
    }
  }

  @override
  void dispose() { timer?.cancel(); notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final w = widget.data.activeWalk;
    if (w == null) return Scaffold(body: Center(child: Text(hi ? 'कोई सक्रिय वॉक नहीं' : 'No active walk')));
    final d = DateTime.now().difference(w.startedAt);
    final clock = d.inHours.toString().padLeft(2, '0') + ':' +
      (d.inMinutes % 60).toString().padLeft(2, '0') + ':' + (d.inSeconds % 60).toString().padLeft(2, '0');
    return Scaffold(appBar: AppBar(title: Text(hi ? 'लाइव वॉक' : 'Live walk')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: appOrange, borderRadius: BorderRadius.circular(24)),
          child: Column(children: [
            const Icon(Icons.pets, color: Colors.white, size: 38),
            Text(w.petName, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            Text(w.customerName, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 20),
            Text(clock, style: const TextStyle(color: Colors.white, fontSize: 42, fontWeight: FontWeight.w800)),
          ])),
        const SizedBox(height: 16),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(hi ? 'GPS बैकग्राउंड ट्रैकिंग' : 'Background GPS tracking', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text((hi ? 'GPS पॉइंट: ' : 'GPS points: ') + w.route.length.toString()),
          Text((hi ? 'दूरी: ' : 'Distance: ') + (w.distanceMeters / 1000).toStringAsFixed(2) + ' km'),
          Text(gpsStatus),
        ]))),
        TextField(
          controller: notes,
          maxLines: 3,
          onChanged: (value) {
            unawaited(widget.data.updateActiveWalkNotes(value));
          },
          decoration: InputDecoration(
            labelText: hi ? 'वॉक नोट्स' : 'Walk notes',
            helperText: hi
                ? 'नोट्स अपने आप सेव होते हैं।'
                : 'Notes are saved automatically.',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.all(16)),
          onPressed: _finishing ? null : _confirmFinish,
          icon: _finishing
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.check_circle),
          label: Text(_finishing
              ? (hi ? 'सेव हो रहा है…' : 'Saving…')
              : (hi ? 'वॉक पूरी करें' : 'Finish walk')),
        ),
      ]));
  }
}

class _WalkTile extends StatelessWidget {
  const _WalkTile({required this.item, required this.start});
  final ({WalkCustomer customer, DateTime at}) item;
  final VoidCallback start;
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = item.customer; final at = item.at;
    final date = DateUtils.isSameDay(at, DateTime.now()) ? (hi ? 'आज' : 'Today') : at.day.toString() + '/' + at.month.toString();
    final clock = formatClock(at);
    return Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.pets, color: appOrange)),
      title: Text(c.petName.isEmpty ? c.name : c.petName),
      subtitle: Text(c.name + ' • ' + date + ' • ' + clock),
      trailing: IconButton(onPressed: start, icon: const Icon(Icons.play_circle_fill, color: appOrange, size: 32)),
      onTap: start));
  }
}

Widget _empty(String message) => Card(child: Padding(padding: const EdgeInsets.all(28),
  child: Center(child: Column(children: [const Icon(Icons.event_note, size: 38), const SizedBox(height: 10), Text(message)]))));

void openAddCustomerSearch(BuildContext context, AppData data) {
  Navigator.push(context, MaterialPageRoute(
    builder: (_) => AddCustomerSearchPage(data: data),
  ));
}

class AddCustomerSearchPage extends StatefulWidget {
  const AddCustomerSearchPage({super.key, required this.data});
  final AppData data;
  @override
  State<AddCustomerSearchPage> createState() => _AddCustomerSearchPageState();
}

class _AddCustomerSearchPageState extends State<AddCustomerSearchPage> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<WalkCustomer> get matches {
    final query = search.text.trim().toLowerCase();
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    if (query.isEmpty) return [];
    return widget.data.customers.where((customer) {
      final nameMatch = customer.name.toLowerCase().contains(query);
      final phoneDigits = customer.phone.replaceAll(RegExp(r'[^0-9]'), '');
      return nameMatch || (digits.isNotEmpty && phoneDigits.contains(digits));
    }).toList();
  }

  void _addNew() {
    _edit(context, widget.data, null, initialPhone: search.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final results = matches;
    final query = search.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'ग्राहक जोड़ें' : 'Add Customer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: search,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hi ? 'नाम या मोबाइल नंबर खोजें' : 'Search name or mobile number',
            hintText: hi ? 'नाम या फोन नंबर' : 'Name or phone number',
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        if (query.isEmpty)
          Text(hi ? 'पुराने ग्राहक को खोजने के लिए नाम या मोबाइल नंबर लिखें।' : 'Enter a name or mobile number to find an existing customer.')
        else if (results.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(hi ? 'कोई पुराना ग्राहक नहीं मिला। नया ग्राहक जोड़ सकते हैं।' : 'No existing customer found. You can add a new customer.'),
          ))
        else ...[
          Text(hi ? 'मिले हुए ग्राहक' : 'Matching customers',
            style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ...results.map((customer) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.pets)),
            title: Text(customer.name.isEmpty ? customer.phone : customer.name),
            subtitle: Text('${customer.phone} • ${customer.petName}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => CustomerProfilePage(
                data: widget.data,
                customer: customer,
                onEdit: () => _edit(context, widget.data, customer),
              ),
            )),
          ))),
        ],
        const SizedBox(height: 12),
        if (query.isNotEmpty)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _addNew,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(results.isEmpty
              ? (hi ? 'नया ग्राहक जोड़ें' : 'Add New Customer')
              : (hi ? 'इनमें से कोई नहीं – नया जोड़ें' : 'None of these – Add New')),
          )),
      ]),
    );
  }
}

