import 'dart:async';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../data/app_data.dart';
import '../data/finance_data.dart';
import '../utils/time_format.dart';
import '../services/walk_gps_tracker.dart';
import '../services/auth_service.dart';
import 'reports_page.dart';
import 'calendar_page.dart';
import 'scheduled_walk_details_page.dart';
import 'finance_page.dart';
import 'customer_profile_page.dart';
import 'walk_details_page.dart';
import 'notifications_page.dart';
const appOrange = Color(0xFFF47B20);

/// Encodes a full 10-digit Open Location Code (Plus Code).
String _fullPlusCode(double latitude, double longitude) {
  const alphabet = '23456789CFGHJMPQRVWX';
  const resolutions = [20.0, 1.0, 0.05, 0.0025, 0.000125];
  var lat = (latitude + 90.0).clamp(0.0, 180.0 - 1e-10).toDouble();
  var lon = ((longitude + 180.0) % 360.0);
  if (lon < 0) lon += 360.0;
  final code = StringBuffer();
  for (final resolution in resolutions) {
    final latDigit = (lat / resolution).floor().clamp(0, 19);
    final lonDigit = (lon / resolution).floor().clamp(0, 19);
    code
      ..write(alphabet[latDigit])
      ..write(alphabet[lonDigit]);
    lat -= latDigit * resolution;
    lon -= lonDigit * resolution;
  }
  final digits = code.toString();
  return digits.substring(0, 8) + '+' + digits.substring(8);
}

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
          Text((hi ? 'पूरी वॉक: ' : 'Completed walks: ') + data.walks.where((w) => w.finishedAt != null && !w.customerUnavailable && w.status != 'missed').length.toString(),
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
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FinancePage(appData: data))))),
      Card(child: ListTile(leading: const Icon(Icons.calendar_month, color: appOrange),
        title: Text(hi ? 'महीने का कैलेंडर' : 'Monthly calendar'),
        subtitle: Text(hi ? 'तारीख के अनुसार आगामी वॉक देखें' : 'View upcoming walks by date'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(data: data))))),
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
      else ...items.map((e) => _WalkTile(item: e, start: () => start(e.customer, e.at),
        walkAlreadyActive: data.activeWalk != null,
        unavailable: (reason) => data.markCustomerUnavailable(e.customer, e.at, reason))),
    ]);
  }
}

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key, required this.data, this.showAppBar = false});
  final AppData data;
  final bool showAppBar;

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final query = _search.text.trim().toLowerCase();
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final customers = widget.data.customers.where((c) {
      if (query.isEmpty) return true;
      return c.name.toLowerCase().contains(query) ||
          c.petName.toLowerCase().contains(query) ||
          (digits.isNotEmpty && c.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits));
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.showAppBar ? AppBar(title: Text(hi ? 'ग्राहक' : 'Customers')) : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: hi
                  ? 'डॉग नाम, ग्राहक नाम या मोबाइल नंबर खोजें'
                  : 'Search dog name, customer name or mobile number',
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: hi ? 'खोज हटाएँ' : 'Clear search',
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
              border: const OutlineInputBorder(),
              filled: true,
            ),
          ),
        ),
        Expanded(
          child: widget.data.customers.isEmpty
              ? _empty(hi ? 'अभी कोई ग्राहक नहीं है' : 'No customers yet')
              : customers.isEmpty
                  ? _empty(hi ? 'कोई ग्राहक नहीं मिला' : 'No matching customers found')
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: customers.map((c) => Card(
                        child: ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.pets, color: appOrange)),
                          title: Text(c.name),
                          subtitle: Text(c.petName + ' • ' + c.phone),
                          onTap: () => Navigator.push(context, MaterialPageRoute(
                            builder: (_) => CustomerProfilePage(
                              data: widget.data,
                              customer: c,
                            ),
                          )),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'toggle') {
                                try {
                                  await widget.data.setCustomerActive(c.id, !c.active);
                                } catch (error) {
                                  if (context.mounted) {
                                    final hi = Localizations.localeOf(context).languageCode == 'hi';
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                      content: Text(hi
                                        ? 'Cloud में बदलाव सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
                                        : 'Change was not saved to Cloud. Check your connection and retry.'),
                                    ));
                                  }
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'toggle', child: Text(c.active
                                  ? (hi ? 'सेवा रोकें' : 'Stop service')
                                  : (hi ? 'फिर शुरू करें' : 'Rejoin'))),
                            ],
                          ),
                        ),
                      )).toList(),
                    ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: appOrange,
        foregroundColor: Colors.white,
        onPressed: () => openAddCustomerSearch(context, widget.data),
        icon: const Icon(Icons.add),
        label: Text(hi ? 'ग्राहक जोड़ें' : 'Add customer'),
      ),
    );
  }
}

class BookingsPage extends StatefulWidget {
  const BookingsPage({super.key, required this.data});
  final AppData data;

  @override
  State<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<BookingsPage> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final query = _search.text.trim().toLowerCase();
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final entries = widget.data.bookings.map((booking) {
      final matches = widget.data.customers.where((c) => c.id == booking.customerId);
      return (booking: booking, customer: matches.isEmpty ? null : matches.first);
    }).where((entry) {
      final customer = entry.customer;
      if (query.isEmpty) return true;
      if (customer == null) return false;
      return customer.name.toLowerCase().contains(query) ||
          customer.petName.toLowerCase().contains(query) ||
          (digits.isNotEmpty &&
              customer.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits));
    }).toList()
      ..sort((a, b) => b.booking.startDate.compareTo(a.booking.startDate));

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: hi
                ? 'डॉग नाम, ग्राहक नाम या मोबाइल नंबर खोजें'
                : 'Search dog name, customer name or mobile number',
            suffixIcon: _search.text.isEmpty ? null : IconButton(
              icon: const Icon(Icons.clear),
              tooltip: hi ? 'खोज हटाएँ' : 'Clear search',
              onPressed: () { _search.clear(); setState(() {}); },
            ),
            border: const OutlineInputBorder(),
            filled: true,
          ),
        ),
      ),
      Expanded(
        child: entries.isEmpty
            ? _empty(query.isEmpty
                ? (hi ? 'अभी कोई Booking नहीं है' : 'No bookings yet')
                : (hi ? 'कोई Booking नहीं मिली' : 'No matching bookings found'))
            : ListView(
                padding: const EdgeInsets.all(12),
                children: entries.map((entry) {
                  final booking = entry.booking;
                  final customer = entry.customer;
                  final title = customer == null
                      ? (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer unavailable')
                      : (customer.petName.isEmpty ? customer.name : customer.petName);
                  final subtitle = customer == null ? booking.customerId :
                      '${customer.name} • ${customer.phone}\n'
                      '${booking.startDate.day}/${booking.startDate.month}/${booking.startDate.year} • '
                      '${booking.isOpen ? (hi ? 'चालू' : 'Open') : (hi ? 'बंद' : 'Closed')}';
                  return Card(child: ListTile(
                    leading: Icon(
                      booking.isOpen ? Icons.event_available : Icons.event_busy,
                      color: booking.isOpen ? Colors.green : Colors.grey,
                    ),
                    title: Text(title),
                    subtitle: Text(subtitle),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: customer == null ? null : () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => BookingDetailsPage(
                        data: widget.data, customer: customer, booking: booking,
                      )),
                    ),
                  ));
                }).toList(),
              ),
      ),
    ]);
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
      ...items.map((e) => _WalkTile(item: e, start: () => start(e.customer, e.at), walkAlreadyActive: data.activeWalk != null, unavailable: (reason) => data.markCustomerUnavailable(e.customer, e.at, reason))),
    ]);
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.data});
  final AppData data;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}
class _HistoryPageState extends State<HistoryPage> {
  String filter = 'all';
  String query = '';
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final all = widget.data.walks.where((w) => w.finishedAt != null || w.customerUnavailable).toList()
      ..sort((a,b) => (b.finishedAt ?? b.scheduledAt).compareTo(a.finishedAt ?? a.scheduledAt));
    final completed = all.where((w) => !w.customerUnavailable && w.status != 'missed').length;
    final unavailable = all.where((w) => w.customerUnavailable).length;
    final items = all.where((w) {
      final q = query.toLowerCase().trim();
      final matchFilter = filter == 'all' || (filter == 'completed' && !w.customerUnavailable && w.status != 'missed') || (filter == 'unavailable' && w.customerUnavailable);
      return matchFilter && (q.isEmpty || w.customerName.toLowerCase().contains(q) || w.petName.toLowerCase().contains(q) || w.unavailableReason.toLowerCase().contains(q));
    }).toList();
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16,12,16,8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(hi ? 'वॉक हिस्ट्री' : 'Walk history', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(hi ? 'पूरी हुई और Customer Unavailable वॉक्स' : 'Completed and Customer Unavailable walks'),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _historyCount(context, 'Completed', completed, Icons.check_circle, Colors.green)),
          const SizedBox(width: 10),
          Expanded(child: _historyCount(context, 'Customer Unavailable', unavailable, Icons.person_off, Colors.deepOrange)),
        ]),
        const SizedBox(height: 12),
        TextField(onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(hintText: hi ? 'ग्राहक या पेट खोजें' : 'Search customer or pet', prefixIcon: const Icon(Icons.search), filled: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
        const SizedBox(height: 8),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          ChoiceChip(label: Text(hi ? 'सभी' : 'All'), selected: filter == 'all', onSelected: (_) => setState(() => filter = 'all')),
          const SizedBox(width: 8),
          ChoiceChip(label: const Text('Completed'), selected: filter == 'completed', onSelected: (_) => setState(() => filter = 'completed')),
          const SizedBox(width: 8),
          ChoiceChip(label: const Text('Customer Unavailable'), selected: filter == 'unavailable', onSelected: (_) => setState(() => filter = 'unavailable')),
        ])),
      ])),
      Expanded(child: items.isEmpty
        ? Center(child: _empty(hi ? 'इस फ़िल्टर में कोई रिकॉर्ड नहीं है' : 'No walks match this filter'))
        : ListView.separated(padding: const EdgeInsets.fromLTRB(12,4,12,20), itemCount: items.length,
          separatorBuilder: (_,__) => const SizedBox(height: 8),
          itemBuilder: (context,index) {
            final w = items[index];
            final isUnavailable = w.customerUnavailable;
            final color = isUnavailable ? Colors.deepOrange : Colors.green;
            final when = formatDateTime(isUnavailable ? w.scheduledAt : (w.finishedAt ?? w.startedAt));
            final distance = w.distanceMeters >= 1000 ? (w.distanceMeters / 1000).toStringAsFixed(2) + ' km' : w.distanceMeters.toStringAsFixed(0) + ' m';
            final duration = w.durationSeconds >= 60
              ? (w.durationSeconds ~/ 60).toString() + ' min'
              : w.durationSeconds.toString() + ' sec';
            return Card(clipBehavior: Clip.antiAlias, child: InkWell(
              onTap: isUnavailable ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: w))),
              child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(backgroundColor: color.withOpacity(.12), child: Icon(isUnavailable ? Icons.person_off : Icons.pets, color: color)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(w.petName.isEmpty ? w.customerName : w.petName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(w.customerName, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ])),
                  Flexible(child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(18)),
                    child: Text(isUnavailable ? 'Customer Unavailable' : 'Completed', style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)))),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  const Icon(Icons.calendar_today_outlined, size: 14), const SizedBox(width: 6),
                  Expanded(child: Text(when, style: const TextStyle(fontSize: 12))),
                  if (!isUnavailable) Text(duration + '  •  ' + distance, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
                if (isUnavailable && w.unavailableReason.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(width: double.infinity, padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                    child: Text('Reason: ' + w.unavailableReason, style: const TextStyle(fontSize: 12))),
                ],
                if (!isUnavailable) Align(alignment: Alignment.centerRight, child: Text(hi ? 'रूट और डिटेल देखें  ›' : 'View route & details  ›',
                  style: const TextStyle(color: appOrange, fontWeight: FontWeight.w700, fontSize: 12))),
              ])),
            ));
          })),
    ]);
  }
}
Widget _historyCount(BuildContext context, String label, int count, IconData icon, Color color) =>
  Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: color.withOpacity(.08), borderRadius: BorderRadius.circular(15)),
    child: Row(children: [Icon(icon,color:color), const SizedBox(width:8), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(count.toString(), style: TextStyle(fontSize:20,fontWeight:FontWeight.w800,color:color)),
      Text(label, maxLines:2, overflow:TextOverflow.ellipsis, style: const TextStyle(fontSize:10)),
    ]))]));

class LiveWalkPage extends StatefulWidget {
  const LiveWalkPage({super.key, required this.data});
  final AppData data;
  @override
  State<LiveWalkPage> createState() => _LiveWalkPageState();
}
class _LiveWalkPageState extends State<LiveWalkPage> {
  Timer? timer;
  final notes = TextEditingController();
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
    setState(() {});
    if (!started) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      final status = WalkGpsTracker.instance.status.value;
      final message = switch (status) {
        'location_disabled' => hi ? 'GPS बंद है। लोकेशन चालू करके Retry करें।' : 'GPS is turned off. Enable Location and retry.',
        'permission_denied' || 'permission_denied_forever' => hi ? 'GPS अनुमति नहीं मिली। Settings में Location अनुमति दें।' : 'Location permission is missing. Allow it in Settings.',
        'save_error' => hi ? 'GPS रूट Cloud में सेव नहीं हुआ। नेटवर्क जाँचकर Retry करें।' : 'GPS route was not saved to Cloud. Check your connection and retry.',
        _ => hi ? 'GPS शुरू नहीं हो पाया। दोबारा कोशिश करें।' : 'GPS could not start. Please retry.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        action: SnackBarAction(label: hi ? 'Retry' : 'Retry', onPressed: _startGps),
        duration: const Duration(seconds: 8),
      ));
    }
  }
  Future<void> _changeReliefCount({required bool pee, required int delta}) async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final label = pee ? (hi ? 'पेशाब (Pee)' : 'Pee') : (hi ? 'पॉटी (Poop)' : 'Poop');
    final current = widget.data.activeWalk;
    if (current == null) return;
    final count = pee ? current.peeCount : current.poopCount;
    if (delta < 0 && count == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi ? '$label की गिनती पहले से 0 है।' : '$label count is already 0.'),
      ));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'कन्फर्म करें' : 'Confirm'),
        content: Text(hi
            ? '$label की गिनती ${delta > 0 ? '1 बढ़ाएँ' : '1 घटाएँ'}?'
            : '${delta > 0 ? 'Add' : 'Remove'} one $label count?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hi ? 'हाँ, कन्फर्म करें' : 'Yes, confirm')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.data.updateActiveWalkReliefCount(pee: pee, delta: delta);
      if (mounted) setState(() {});
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi
          ? 'बदलाव Cloud में सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
          : 'Change was not saved to Cloud. Check your connection and retry.'),
      ));
    }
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

    final activeWalkId = widget.data.activeWalk?.id;
    if (activeWalkId == null) return;
    setState(() => _finishing = true);
    try {
      await WalkGpsTracker.instance.stop();
      await widget.data.finishWalk(notes: notes.text.trim());
      // Select the walk just completed, not an older finished walk in history.
      final completed = widget.data.walks.firstWhere((walk) => walk.id == activeWalkId);
      // Cloud has already confirmed completion. A local profile-preference
      // read must never turn a completed walk into a misleading save failure.
      var walkerName = 'Bapan Rajbanshi';
      try {
        final profilePrefs = await SharedPreferences.getInstance();
        walkerName = profilePrefs.getString('dojo_walk_owner_profile_name_v1') ?? walkerName;
      } catch (_) {
        // Keep the same default shown in Settings if preferences are unavailable.
      }
      final startPoint = completed.route.isNotEmpty ? completed.route.first : null;
      final endPoint = completed.route.isNotEmpty ? completed.route.last : null;
      String coordinate(Map<String, dynamic>? point) => point == null
          ? ''
          : point['lat']!.toStringAsFixed(6) + ', ' + point['lon']!.toStringAsFixed(6);
      String locationCode(Map<String, dynamic>? point) => point == null
          ? ''
          : _fullPlusCode(point['lat']!, point['lon']!);
      if (mounted) {
        final navigator = Navigator.of(context);
        Navigator.pop(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!navigator.mounted) return;
          showModalBottomSheet<void>(
            context: navigator.context,
            useSafeArea: true,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (sheetContext) {
              final hindi = Localizations.localeOf(sheetContext).languageCode == 'hi';
              final minutes = completed.durationSeconds ~/ 60;
              final seconds = completed.durationSeconds % 60;
              final distance = completed.distanceMeters >= 1000
                  ? (completed.distanceMeters / 1000).toStringAsFixed(2) + ' km'
                  : completed.distanceMeters.toStringAsFixed(0) + ' m';
              final report = 'DOJO WALK — Walk Report\n'
                  + 'Walker: ' + walkerName + '\n'
                  + 'Pet: ' + completed.petName + '\n'
                  + 'Customer: ' + completed.customerName + '\n'
                  + 'Duration: ' + minutes.toString() + 'm ' + seconds.toString() + 's\n'
                  + 'Distance: ' + distance + '\n'
                  + 'GPS route: ' + (completed.route.isEmpty ? 'Not available' : 'Recorded (' + completed.route.length.toString() + ' points)') + '\n'
                  + (startPoint == null ? '' : 'Start location: ' + coordinate(startPoint) + '\nStart Plus Code: ' + locationCode(startPoint) + '\nStart map: https://maps.google.com/?q=' + coordinate(startPoint).replaceAll(' ', '') + '\n')
                  + (endPoint == null ? '' : 'End location: ' + coordinate(endPoint) + '\nEnd Plus Code: ' + locationCode(endPoint) + '\nEnd map: https://maps.google.com/?q=' + coordinate(endPoint).replaceAll(' ', '') + '\n')
                  + 'Notes: ' + completed.notes;
              return Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(
                    color: Theme.of(sheetContext).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ))),
                  Row(children: [
                    Expanded(child: Text(hindi ? 'वॉक पूरी हो गई!' : 'Walk Completed!',
                      style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                    IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                  ]),
                  Row(children: [
                    const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 8),
                    Text(hindi ? 'आपकी वॉक रिपोर्ट तैयार है।' : 'Your walk report is ready.'),
                  ]),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Theme.of(sheetContext).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(completed.petName, style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text((hindi ? 'वॉकर: ' : 'Walker: ') + walkerName),
                      Text((hindi ? 'ग्राहक: ' : 'Customer: ') + completed.customerName),
                      const SizedBox(height: 8),
                      Text((hindi ? 'अवधि: ' : 'Duration: ') + minutes.toString() + 'm ' + seconds.toString() + 's'),
                      Text((hindi ? 'दूरी: ' : 'Distance: ') + distance),
                      if (startPoint != null) Text((hindi ? 'शुरुआती लोकेशन: ' : 'Start location: ') + coordinate(startPoint)),
                      if (endPoint != null) Text((hindi ? 'अंतिम लोकेशन: ' : 'End location: ') + coordinate(endPoint)),
                      if (completed.route.isNotEmpty) Text(hindi ? 'GPS रूट रिकॉर्ड उपलब्ध है' : 'GPS route recorded'),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    onPressed: () => Share.share(report, subject: 'DOJO WALK — Walk Report'),
                    icon: const Icon(Icons.share),
                    label: Text(hindi ? 'रिपोर्ट शेयर करें' : 'Share Report'),
                  ),
                ]),
              );
            },
          );
        });
      }
    } catch (error) {
      if (!mounted) return;
      final online = await AuthService.hasInternetAccess();
      if (!mounted) return;
      setState(() => _finishing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(!online
          ? (hi ? 'इंटरनेट कनेक्शन नहीं है। वॉक अभी पूरी नहीं हुई। इंटरनेट चालू करके Finish दोबारा करें।' : 'No internet connection. The walk is still active. Reconnect and try Finish again.')
          : (hi ? 'इंटरनेट चालू है, लेकिन Cloud Server ने वॉक स्वीकार नहीं की। वॉक अभी जारी है। Retry करें।' : 'Cloud Server did not accept the walk. The walk is still active. Please retry.')),
        duration: const Duration(seconds: 8),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(hi ? 'लाइव वॉक' : 'Live walk'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          Positioned.fill(child: _LiveWalkMap(points: w.route, hi: hi, expanded: true)),
          DraggableScrollableSheet(
            initialChildSize: 0.30,
            minChildSize: 0.16,
            maxChildSize: 0.88,
            snap: true,
            snapSizes: const [0.30, 0.58, 0.88],
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 14, offset: Offset(0, -3))],
              ),
              child: ListView(
                controller: scrollController,
                padding: EdgeInsets.fromLTRB(18, 10, 18, 28 + MediaQuery.of(context).padding.bottom),
                children: [
                  Center(child: Container(
                    width: 42, height: 5,
                    decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(8)),
                  )),
                  const SizedBox(height: 14),
                  Row(children: [
                    const CircleAvatar(backgroundColor: appOrange, child: Icon(Icons.pets, color: Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(w.petName, style: Theme.of(context).textTheme.titleLarge),
                      Text(w.customerName, style: const TextStyle(color: Colors.grey)),
                    ])),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(20)),
                      child: Text(hi ? '● LIVE' : '● LIVE', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: appOrange, borderRadius: BorderRadius.circular(18)),
                    child: Column(children: [
                      Text(hi ? 'चल रहा समय' : 'ELAPSED TIME', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(clock, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: _liveMetric(hi ? 'दूरी' : 'Distance', (w.distanceMeters / 1000).toStringAsFixed(2) + ' km', Icons.route)),
                    const SizedBox(width: 10),
                    Expanded(child: _liveMetric(hi ? 'GPS पॉइंट' : 'GPS points', w.route.length.toString(), Icons.location_on_outlined)),
                  ]),
                  const SizedBox(height: 14),
                  Card(child: Padding(padding: const EdgeInsets.all(14), child: ValueListenableBuilder<String>(
                    valueListenable: WalkGpsTracker.instance.status,
                    builder: (context, status, _) {
                      final message = status == 'tracking'
                          ? (hi ? 'GPS ट्रैकिंग चालू है। Android की स्थायी notification दिखनी चाहिए।' : 'GPS tracking is active. The Android ongoing notification should be visible.')
                          : status == 'location_disabled'
                              ? (hi ? 'फोन की Location बंद है। Location चालू करके दोबारा कोशिश करें।' : 'Phone Location is turned off. Enable Location and retry.')
                              : status == 'permission_denied'
                                  ? (hi ? 'Location permission नहीं मिली। अनुमति देकर दोबारा कोशिश करें।' : 'Location permission was denied. Grant permission and retry.')
                                  : status == 'permission_denied_forever'
                                      ? (hi ? 'Location permission स्थायी रूप से बंद है। Android App Settings में अनुमति दें।' : 'Location permission is blocked. Allow it in Android App Settings.')
                                      : status == 'stream_error'
                                          ? (hi ? 'GPS stream में समस्या आई। दोबारा ट्रैकिंग शुरू करें।' : 'The GPS stream failed. Restart tracking.')
                                          : status == 'save_error'
                                              ? (hi ? 'GPS पॉइंट सेव नहीं हो पाया। अगला पॉइंट आने पर फिर कोशिश होगी।' : 'A GPS point could not be saved. The next point will retry.')
                                              : status == 'start_error'
                                                  ? (hi ? 'GPS शुरू नहीं हो पाया। Location और permission जाँचें।' : 'GPS could not start. Check Location and permissions.')
                                                  : status == 'starting'
                                                      ? (hi ? 'GPS सिग्नल का इंतज़ार है…' : 'Waiting for the first GPS fix…')
                                                      : (hi ? 'GPS शुरू किया जा रहा है…' : 'Starting GPS…');
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(hi ? 'GPS ट्रैकिंग स्थिति' : 'GPS tracking status', style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text(message),
                        if (status != 'tracking')
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () async {
                                if (status == 'location_disabled') {
                                  await Geolocator.openLocationSettings();
                                } else if (status == 'permission_denied_forever') {
                                  await Geolocator.openAppSettings();
                                } else {
                                  await _startGps();
                                }
                              },
                              icon: Icon(status == 'location_disabled' || status == 'permission_denied_forever'
                                  ? Icons.settings : Icons.gps_fixed),
                              label: Text(status == 'location_disabled'
                                  ? (hi ? 'Location Settings खोलें' : 'Open Location settings')
                                  : status == 'permission_denied_forever'
                                      ? (hi ? 'App Settings खोलें' : 'Open App settings')
                                      : (hi ? 'GPS दोबारा शुरू करें' : 'Retry GPS tracking')),
                            ),
                          ),
                      ]);
                    },
                  ))),
                  TextField(
                    controller: notes,
                    maxLines: 3,
                    onChanged: (value) => unawaited(widget.data.updateActiveWalkNotes(value)),
                    decoration: InputDecoration(
                      labelText: hi ? 'वॉक नोट्स' : 'Walk notes',
                      helperText: hi ? 'नोट्स अपने आप सेव होते हैं।' : 'Notes are saved automatically.',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(hi ? 'पेशाब और पॉटी' : 'Pee & Poop',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _reliefCounter(
                      label: hi ? 'पेशाब (Pee)' : 'Pee',
                      count: w.peeCount,
                      icon: Icons.water_drop_outlined,
                      onMinus: () => _changeReliefCount(pee: true, delta: -1),
                      onPlus: () => _changeReliefCount(pee: true, delta: 1),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: _reliefCounter(
                      label: hi ? 'पॉटी (Poop)' : 'Poop',
                      count: w.poopCount,
                      icon: Icons.pets,
                      onMinus: () => _changeReliefCount(pee: false, delta: -1),
                      onPlus: () => _changeReliefCount(pee: false, delta: 1),
                    )),
                  ]),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.all(16)),
                      onPressed: _finishing ? null : _confirmFinish,
                      icon: _finishing
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle),
                      label: Text(_finishing ? (hi ? 'सेव हो रहा है…' : 'Saving…') : (hi ? 'वॉक पूरी करें' : 'Finish walk')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _reliefCounter({required String label, required int count, required IconData icon,
  required VoidCallback onMinus, required VoidCallback onPlus}) => Card(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: appOrange, size: 19),
        const SizedBox(width: 5),
        Flexible(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700),
          overflow: TextOverflow.ellipsis)),
      ]),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(onPressed: onMinus, tooltip: 'Minus', icon: const Icon(Icons.remove_circle_outline)),
        Text('$count', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        IconButton(onPressed: onPlus, tooltip: 'Plus', icon: const Icon(Icons.add_circle_outline, color: appOrange)),
      ]),
    ]),
  ),
);

Widget _liveMetric(String label, String value, IconData icon) => Card(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    child: Row(children: [
      Icon(icon, color: appOrange),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ])),
    ]),
  ),
);

class _LiveWalkMap extends StatelessWidget {
  const _LiveWalkMap({required this.points, required this.hi, this.expanded = false});
  final List<Map<String, dynamic>> points;
  final bool hi;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Container(
        height: expanded ? double.infinity : 280,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_searching, size: 42, color: appOrange),
              const SizedBox(height: 10),
              Text(hi ? 'GPS लोकेशन का इंतज़ार है…' : 'Waiting for GPS location…'),
              const SizedBox(height: 4),
              Text(
                hi ? 'लोकेशन मिलते ही लाइव मैप दिखेगा।' : 'The live map will appear when GPS is available.',
                style: const TextStyle(color: Colors.black54),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final locations = points
        .map((point) => LatLng(point['lat']!, point['lon']!))
        .toList(growable: false);
    final center = locations.last;
    final hasRouteExtent = locations.length >= 2 && locations.any((point) =>
        (point.latitude - locations.first.latitude).abs() > 0.00001 ||
        (point.longitude - locations.first.longitude).abs() > 0.00001);

    return SizedBox(
      height: expanded ? double.infinity : 300,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: FlutterMap(
          key: ValueKey(points.length),
          options: hasRouteExtent
              ? MapOptions(
                  initialCenter: center,
                  initialZoom: 16,
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints(locations),
                    padding: const EdgeInsets.all(36),
                  ),
                )
              : MapOptions(initialCenter: center, initialZoom: 16),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.dojowalk.walk_manager_pro',
            ),
            if (locations.length >= 2)
              PolylineLayer(polylines: [
                Polyline(
                  points: locations,
                  color: appOrange,
                  strokeWidth: 5,
                ),
              ]),
            MarkerLayer(markers: [
              Marker(
                point: locations.first,
                width: 42,
                height: 42,
                child: const Icon(Icons.trip_origin, color: Colors.green, size: 30),
              ),
              if (locations.length > 1)
                Marker(
                  point: locations.last,
                  width: 42,
                  height: 42,
                  child: const Icon(Icons.my_location, color: Colors.red, size: 30),
                ),
            ]),
            const RichAttributionWidget(
              attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
            ),
          ],
        ),
      ),
    );
  }
}

class _WalkTile extends StatefulWidget {
  const _WalkTile({required this.item, required this.start, required this.unavailable, this.walkAlreadyActive = false});
  final ({WalkCustomer customer, DateTime at}) item;
  final VoidCallback start;
  final bool walkAlreadyActive;
  final Future<void> Function(String reason) unavailable;
  @override
  State<_WalkTile> createState() => _WalkTileState();
}

class _WalkTileState extends State<_WalkTile> {
  Timer? _statusTimer;
  @override
  void initState() {
    super.initState();
    _statusTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }
  @override
  void dispose() { _statusTimer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = widget.item.customer; final at = widget.item.at;
    final date = DateUtils.isSameDay(at, DateTime.now()) ? (hi ? 'आज' : 'Today') : at.day.toString() + '/' + at.month.toString();
    final clock = formatClock(at);
    final late = !DateTime.now().isBefore(at.add(const Duration(minutes: 5)));
    return Card(child: ListTile(
      leading: const CircleAvatar(child: Icon(Icons.pets, color: appOrange)),
      title: Text(c.petName.isEmpty ? c.name : c.petName),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c.name + ' • ' + date + ' • ' + clock),
        const SizedBox(height: 4),
        Text(late ? (hi ? 'लेट (Late)' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled'),
          style: TextStyle(fontWeight: FontWeight.w600, color: late ? Colors.deepOrange : Colors.blueGrey)),
      ]),
      isThreeLine: true,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: hi ? 'वॉक शुरू करें' : 'Start walk', onPressed: widget.start,
          icon: const Icon(Icons.play_circle_fill, color: appOrange, size: 30)),
        PopupMenuButton<String>(
          tooltip: hi ? 'अन्य विकल्प' : 'More options',
          onSelected: (value) async {
            if (value != 'unavailable') return;
            final reason = await _askUnavailableReason(context, hi);
            if (reason == null || reason.trim().isEmpty || !context.mounted) return;
            final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
              title: const Text('Confirm Customer Unavailable'),
              content: Text((c.petName.isEmpty ? c.name : c.petName) + ' will be marked Customer Unavailable for this scheduled walk.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'वापस जाएँ' : 'Cancel')),
                FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hi ? 'कन्फर्म करें' : 'Confirm')),
              ],
            ));
            if (confirmed == true && context.mounted) {
              try {
                await widget.unavailable(reason.trim());
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(hi
                      ? 'यह बदलाव Cloud में सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
                      : 'This change was not saved to Cloud. Check your connection and retry.'),
                  ));
                }
              }
            }
          },
          itemBuilder: (_) => [PopupMenuItem(value: 'unavailable',
            child: Text(hi ? 'Customer Unavailable' : 'Customer Unavailable'))],
        ),
      ]),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ScheduledWalkDetailsPage(
        customer: c, at: at, data: widget.data, start: (_, __) => widget.start(), walkAlreadyActive: widget.walkAlreadyActive,
      )))));
  }
}

Future<String?> _askUnavailableReason(BuildContext context, bool hi) async {
  final controller = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(hi ? 'कस्टमर उपलब्ध नहीं' : 'Customer Unavailable'),
      content: TextField(
        controller: controller, autofocus: true, maxLines: 3,
        decoration: InputDecoration(
          labelText: hi ? 'कारण लिखें' : 'Reason',
          hintText: hi ? 'जैसे: घर पर कोई नहीं था' : 'e.g. Nobody was home',
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext),
          child: Text(hi ? 'रद्द करें' : 'Cancel')),
        FilledButton(onPressed: () {
          if (controller.text.trim().isNotEmpty) Navigator.pop(dialogContext, controller.text.trim());
        }, child: Text(hi ? 'सेव करें' : 'Save')),
      ],
    ),
  );
  controller.dispose();
  return reason;
}

Widget _empty(String message) => Card(child: Padding(padding: const EdgeInsets.all(28),
  child: Center(child: Column(children: [const Icon(Icons.event_note, size: 38), const SizedBox(height: 10), Text(message)]))));


class RejoiningBookingPage extends StatefulWidget {
  const RejoiningBookingPage({super.key, required this.data, required this.customer});
  final AppData data;
  final WalkCustomer customer;
  @override
  State<RejoiningBookingPage> createState() => _RejoiningBookingPageState();
}

class _RejoiningBookingPageState extends State<RejoiningBookingPage> {
  String plan = 'monthly_both';
  String session = 'morning';
  DateTime startDate = DateTime.now();
  bool sundayEnabled = false;
  String sundaySession = 'morning';
  String bookingPaymentStatus = 'pay_later';
  String bookingPaymentMethod = 'cash';
  final TextEditingController bookingPaidAmount = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    bookingPaidAmount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = widget.customer;
    final temporary = plan == 'temporary';
    final once = plan == 'monthly_once';
    final fee = plan == 'monthly_both' ? 2999 : once ? 1999 : 75;
    final days = temporary ? [1, 2, 3, 4, 5, 6, 7] : [
      ...c.days.where((day) => day != 7),
      if (sundayEnabled) 7,
    ]..sort();
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'नई Rejoining Booking' : 'New rejoining booking')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.pets)),
          title: Text(c.name), subtitle: Text('${c.petName} • ${c.phone}'))),
        const SizedBox(height: 12),
        Text(hi ? 'नया प्लान चुनें' : 'Choose a new plan', style: Theme.of(context).textTheme.titleMedium),
        RadioListTile<String>(value: 'monthly_both', groupValue: plan, onChanged: (v) => setState(() => plan = v!), title: Text(hi ? 'सुबह + शाम – ₹2,999/माह' : 'Morning + Evening – ₹2,999/month')),
        RadioListTile<String>(value: 'monthly_once', groupValue: plan, onChanged: (v) => setState(() => plan = v!), title: Text(hi ? 'रोज़ एक वॉक – ₹1,999/माह' : 'One walk daily – ₹1,999/month')),
        RadioListTile<String>(value: 'temporary', groupValue: plan, onChanged: (v) => setState(() => plan = v!), title: Text(hi ? 'टेम्पररी – ₹75/पूरी वॉक' : 'Temporary – ₹75/completed walk')),
        if (once) ...[
          const Divider(),
          Text(hi ? 'रोज़ का समय' : 'Daily session'),
          RadioListTile<String>(value: 'morning', groupValue: session, onChanged: (v) => setState(() => session = v!), title: Text(hi ? 'सुबह' : 'Morning')),
          RadioListTile<String>(value: 'evening', groupValue: session, onChanged: (v) => setState(() => session = v!), title: Text(hi ? 'शाम' : 'Evening')),
        ],
        ListTile(
          title: Text(hi ? 'शुरू होने की तारीख' : 'Start date'),
          subtitle: Text('${startDate.day}/${startDate.month}/${startDate.year}'),
          trailing: const Icon(Icons.calendar_month),
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: startDate,
              firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (picked != null) setState(() => startDate = DateTime(picked.year, picked.month, picked.day));
          },
        ),
        if (!temporary) ...[
          CheckboxListTile(value: sundayEnabled, onChanged: (v) => setState(() => sundayEnabled = v ?? false),
            title: Text(hi ? 'रविवार की वॉक भी रखें' : 'Include Sunday walks')),
          if (sundayEnabled)
            DropdownButtonFormField<String>(value: sundaySession,
              decoration: InputDecoration(labelText: hi ? 'रविवार का समय' : 'Sunday session'),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'केवल सुबह' : 'Morning only')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'केवल शाम' : 'Evening only')),
                DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह + शाम' : 'Morning + Evening')),
              ], onChanged: (v) => setState(() => sundaySession = v ?? 'morning')),
        ] else
          ListTile(leading: const Icon(Icons.check_circle, color: Colors.green),
            title: Text(hi ? 'टेम्पररी प्लान में रविवार शामिल है' : 'Sunday is included in temporary plan')),
        const Divider(),
        Text(hi ? 'पेमेंट जानकारी' : 'Payment details', style: Theme.of(context).textTheme.titleMedium),
        DropdownButtonFormField<String>(
          value: bookingPaymentStatus,
          decoration: InputDecoration(labelText: hi ? 'पेमेंट स्थिति' : 'Payment status'),
          items: [
            DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
            DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस मिली' : 'Paid – fully paid')),
          ],
          onChanged: (v) => setState(() => bookingPaymentStatus = v ?? 'pay_later'),
        ),
        if (bookingPaymentStatus != 'pay_later') ...[
          DropdownButtonFormField<String>(
            value: bookingPaymentMethod,
            decoration: InputDecoration(labelText: hi ? 'पेमेंट का तरीका' : 'Payment method'),
            items: [
              DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
              DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI (सिर्फ रिकॉर्ड)' : 'Online UPI (record only)')),
            ],
            onChanged: (v) => setState(() => bookingPaymentMethod = v ?? 'cash'),
          ),
          TextField(controller: bookingPaidAmount, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: hi ? 'मिली हुई रकम (₹)' : 'Amount received (₹)')),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving ? null : () async {
            final received = bookingPaymentStatus == 'pay_later' ? 0 : (int.tryParse(bookingPaidAmount.text.trim()) ?? 0);
            if (bookingPaymentStatus == 'paid' && !temporary && received != fee) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Paid के लिए पूरी फीस दर्ज करें।' : 'Enter the full plan fee for Paid.')));
              return;
            }
            if (bookingPaymentStatus != 'pay_later' && received <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'मिली हुई रकम दर्ज करें।' : 'Enter the amount received.')));
              return;
            }
            setState(() => saving = true);
            final effectiveSession = once ? session : temporary ? c.walkSession : 'both';
            final booking = WalkBooking(
              id: 'booking-${DateTime.now().microsecondsSinceEpoch}',
              customerId: c.id, billingPlan: plan, startDate: startDate, fee: fee,
              days: days,
              time: effectiveSession == 'evening' ? (c.eveningTime.isNotEmpty ? c.eveningTime : c.time) : c.time,
              eveningTime: effectiveSession == 'both' ? (c.eveningTime.isNotEmpty ? c.eveningTime : '18:00') : '',
              walkSession: effectiveSession,
              sundaySession: temporary ? (c.walkSession == 'evening' ? 'evening' : 'both') : sundayEnabled ? sundaySession : 'off',
              durationMinutes: once || plan == 'monthly_both' ? 30 : c.durationMinutes,
            );
            final payment = received > 0 ? FinanceEntry(
              id: 'finance-${DateTime.now().microsecondsSinceEpoch}', title: c.name,
              amount: received, date: DateTime.now(), note: 'Booking payment',
              customerId: c.id, bookingId: booking.id,
              paymentMethod: bookingPaymentMethod,
              paymentStatus: bookingPaymentStatus == 'paid' ? 'paid' : 'advance',
            ) : null;
            try {
              await widget.data.saveBookingBundle(booking, payment: payment?.toJson());
              if (payment != null) FinanceData.notifyExternalCloudWrite();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'नई Booking सेव हो गई।' : 'New booking saved.')));
              Navigator.pop(context);
            } catch (_) {
              if (!mounted) return;
              setState(() => saving = false);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Booking Cloud में सेव नहीं हुई।' : 'Booking could not be saved to Cloud.')));
            }
          },
          icon: const Icon(Icons.save),
          label: Text(hi ? 'नई Booking सेव करें' : 'Save new booking'),
        ),
      ]),
    );
  }
}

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
      final customerName = customer.name.trim().toLowerCase();
      final petNames = customer.customerPets.map((pet) => pet.name.trim().toLowerCase()).where((name) => name.isNotEmpty);
      final phoneDigits = customer.phone.replaceAll(RegExp(r'[^0-9]'), '');
      final customerNameMatch = customerName.contains(query);
      final dogNameMatch = petNames.any((name) => name.contains(query));
      final phoneMatch = digits.isNotEmpty && phoneDigits.contains(digits);
      return customerNameMatch || dogNameMatch || phoneMatch;
    }).toList();
  }

  void _addNew() {
    final raw = search.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    _edit(context, widget.data, null,
      initialPhone: digits.length == 10 ? digits : '');
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final results = matches;
    final query = search.text.trim();
    final secondary = Theme.of(context).colorScheme.secondary;
    final onSecondary = Theme.of(context).colorScheme.onSecondary;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'ग्राहक जोड़ें' : 'Add Customer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: search,
          autofocus: true,
          cursorColor: secondary,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hi ? 'मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम खोजें' : 'Search mobile number, customer name or dog name',
            hintText: hi ? 'मोबाइल नंबर / ग्राहक का नाम / डॉग का नाम' : 'Mobile number / customer name / dog name',
            labelStyle: TextStyle(color: secondary),
            floatingLabelStyle: TextStyle(color: secondary),
            prefixIcon: Icon(Icons.search, color: secondary),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary.withOpacity(0.65)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (query.isEmpty)
          Text(hi ? 'ग्राहक का मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम लिखें।' : 'Enter a mobile number, customer name or dog name to find an existing customer.')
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
            subtitle: Text('${customer.phone} • ${customer.customerPets.map((pet) => pet.name).join(', ')}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => RejoiningBookingPage(data: widget.data, customer: customer),
            )),
          ))),
        ],
        const SizedBox(height: 12),
        if (query.isNotEmpty)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: secondary,
              foregroundColor: onSecondary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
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

Future<void> _edit(BuildContext context, AppData data, WalkCustomer? old, {String initialPhone = ''}) async {
  final hi = Localizations.localeOf(context).languageCode == 'hi';
  final name = TextEditingController(text: old?.name ?? '');
  final phone = TextEditingController(text: old?.phone ?? initialPhone);
  final addressFlat = TextEditingController(text: old?.addressFlat ?? '');
  final addressSociety = TextEditingController(text: old?.addressSociety ?? '');
  final addressCity = TextEditingController(text: old?.addressCity.isNotEmpty == true ? old!.addressCity : 'Greater Noida West');
  final addressPin = TextEditingController(text: old?.addressPin ?? '');
  String? addressArea = old?.addressArea.isNotEmpty == true ? old!.addressArea : null;
  final extraPetNames = <TextEditingController>[];
  final pet = TextEditingController(text: old?.petName ?? '');
  final breed = TextEditingController(text: old?.breed ?? '');
  final age = TextEditingController(text: old == null ? '' : old.age.toString());
  String selectedSession = old?.walkSession ?? 'both';
  String selectedBillingPlan = old?.billingPlan == 'monthly_once' || old?.billingPlan == 'temporary' ? old!.billingPlan : 'monthly_both';
  String initialPaymentStatus = 'pay_later';
  String initialPaymentMethod = 'cash';
  bool manualPaymentAmount = false;
  final initialPaidAmount = TextEditingController();
  String selectedSundaySession = old?.sundaySession ?? (old?.billingPlan == 'temporary' ? 'both' : 'off');
  final time = TextEditingController(text: old?.time ?? '07:00');
  // Evening-only customers store their selected evening clock in the time field.
  // Restore it into the visible evening picker when editing.
  final eveningTime = TextEditingController(
    text: old == null
        ? '18:00'
        : selectedSession == 'evening'
            ? old.time
            : (old.eveningTime.trim().isNotEmpty ? old.eveningTime : '18:00'),
  );
  final fee = TextEditingController(text: old == null ? (selectedBillingPlan == 'monthly_both' ? '2999' : selectedBillingPlan == 'monthly_once' ? '1999' : '75') : old.fee.toString());
  final duration = TextEditingController(text: old == null ? '30' : old.durationMinutes.toString());
  final notes = TextEditingController(text: old?.notes ?? '');
  final days = <int>{...(old?.days ?? [1, 2, 3, 4, 5, 6])};
  if (selectedBillingPlan == 'temporary') {
    days.add(7);
    if (selectedSundaySession == 'off') selectedSundaySession = selectedSession;
  }

  final knownPetNames = data.customers
      .expand((customer) => customer.customerPets.map((pet) => pet.name.trim()))
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  if (old != null && old.petName.trim().isNotEmpty &&
      !knownPetNames.contains(old.petName.trim())) {
    knownPetNames.add(old.petName.trim());
  }
  const newPetValue = '__new_pet__';
  String selectedPet = old?.petName.trim().isNotEmpty == true
      ? old!.petName.trim()
      : newPetValue;

  const breedOptions = [
    'Labrador Retriever', 'Golden Retriever', 'German Shepherd',
    'Pomeranian', 'Beagle', 'Shih Tzu', 'Pug', 'Rottweiler',
    'Doberman', 'Indian Pariah / Indie', 'Husky', 'Boxer',
    'Cocker Spaniel', 'Dachshund', 'Other',
  ];
  String selectedBreed = breedOptions.contains(old?.breed)
      ? old!.breed
      : 'Other';

  const ageOptions = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25];
  const customAgeValue = -1;
  int selectedAge = ageOptions.contains(old?.age ?? 0)
      ? (old?.age ?? 0)
      : customAgeValue;

  const durationOptions = [15, 20, 30, 45, 60, 90];
  const customDurationValue = -1;
  int selectedDuration = durationOptions.contains(old?.durationMinutes ?? 30)
      ? (old?.durationMinutes ?? 30)
      : customDurationValue;

  bool validTime(String value) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value);
    if (match == null) return false;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  String? validate() {
    final morning = time.text.trim();
    final evening = eveningTime.text.trim();
    final ageValue = int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim());
    final feeValue = int.tryParse(fee.text.trim());
    final durationValue = int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim());
    if (pet.text.trim().isEmpty && selectedPet == newPetValue) {
      return hi ? 'पेट का नाम भरें।' : 'Enter the pet name.';
    }
    if (name.text.trim().isEmpty) {
      return hi ? 'ग्राहक का नाम भरें।' : 'Enter the customer name.';
    }
    if (!RegExp(r'^\d{10}$').hasMatch(phone.text.trim())) {
      return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
    }
    if (addressFlat.text.trim().isEmpty || addressSociety.text.trim().isEmpty || addressArea == null || addressCity.text.trim().isEmpty) {
      return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
    }
    if (addressPin.text.trim().isNotEmpty && !RegExp(r'^\d{6}
      return hi ? 'हर पेट का नाम भरें।' : 'Enter each additional pet name.';
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (fee.text.trim().isEmpty || feeValue == null || feeValue < 0) {
      return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : 0;
      if (initialPaymentStatus == 'paid' && expectedCharge > 0 && !manualPaymentAmount && receivedAmount != expectedCharge) {
        return hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.';
      }
      if (initialPaymentStatus == 'advance' && expectedCharge > 0 && receivedAmount >= expectedCharge) {
        return hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.';
      }
    }
    if (days.isEmpty) return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
    if ((selectedSession != 'evening' && !validTime(morning)) ||
        (selectedSession == 'evening' && !validTime(evening)) ||
        (selectedSession == 'both' && !validTime(evening))) {
      return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
    }
    if ((selectedAge == customAgeValue && age.text.trim().isEmpty) ||
        ageValue == null || ageValue < 0 ||
        durationValue == null || durationValue <= 0) {
      return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
          : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम *' : 'Customer name *'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              hint: Text(hi ? 'एरिया चुनें' : 'Select area'),
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = '2999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = '1999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = '75'; days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999' : selectedBillingPlan == 'monthly_once' ? '1999' : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                          : selectedBillingPlan == 'monthly_once' ? '1999'
                          : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                              : selectedBillingPlan == 'monthly_once' ? '1999'
                              : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk session'}: ${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? 'customer-' + DateTime.now().microsecondsSinceEpoch.toString();
    final previousBookings = old == null ? <WalkBooking>[] : data.bookings
        .where((booking) => booking.customerId == savedCustomerId).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : 'legacy-$savedCustomerId';
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: [
        CustomerPet(id: old?.customerPets.first.id ?? 'pet-${DateTime.now().microsecondsSinceEpoch}', name: selectedPet == newPetValue ? pet.text.trim() : selectedPet, breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed, age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0, notes: notes.text.trim()),
        ...extraPetNames.where((e) => e.text.trim().isNotEmpty).map((e) => CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}-${extraPetNames.indexOf(e)}', name: e.text.trim())),
      ],
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = data.bookings.any((booking) => booking.id == initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: DateTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final charge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : selectedBillingPlan == 'temporary' ? 0
          : (int.tryParse(fee.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: 'finance-${DateTime.now().microsecondsSinceEpoch}',
              title: savedCustomer.name,
              amount: received,
              date: DateTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await data.saveCustomerBundle(
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (initialPayment != null) FinanceData.notifyExternalCloudWrite();
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await data.load(); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _field(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)));

Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));


).hasMatch(phone.text.trim())) {
      return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
    }
    if (addressFlat.text.trim().isEmpty || addressSociety.text.trim().isEmpty || addressCity.text.trim().isEmpty) {
      return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
    }
    if (extraPetNames.any((controller) => controller.text.trim().isEmpty)) {
      return hi ? 'हर पेट का नाम भरें।' : 'Enter each additional pet name.';
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (fee.text.trim().isEmpty || feeValue == null || feeValue < 0) {
      return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : 0;
      if (initialPaymentStatus == 'paid' && expectedCharge > 0 && !manualPaymentAmount && receivedAmount != expectedCharge) {
        return hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.';
      }
      if (initialPaymentStatus == 'advance' && expectedCharge > 0 && receivedAmount >= expectedCharge) {
        return hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.';
      }
    }
    if (days.isEmpty) return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
    if ((selectedSession != 'evening' && !validTime(morning)) ||
        (selectedSession == 'evening' && !validTime(evening)) ||
        (selectedSession == 'both' && !validTime(evening))) {
      return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
    }
    if ((selectedAge == customAgeValue && age.text.trim().isEmpty) ||
        ageValue == null || ageValue < 0 ||
        durationValue == null || durationValue <= 0) {
      return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
          : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = '2999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = '1999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = '75'; days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999' : selectedBillingPlan == 'monthly_once' ? '1999' : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                          : selectedBillingPlan == 'monthly_once' ? '1999'
                          : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                              : selectedBillingPlan == 'monthly_once' ? '1999'
                              : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea, addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                      ].join('\\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(hi ? 'सेव करें' : 'Save'),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? 'customer-' + DateTime.now().microsecondsSinceEpoch.toString();
    final previousBookings = old == null ? <WalkBooking>[] : data.bookings
        .where((booking) => booking.customerId == savedCustomerId).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : 'legacy-$savedCustomerId';
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea, addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea, addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: [
        CustomerPet(id: old?.customerPets.first.id ?? 'pet-${DateTime.now().microsecondsSinceEpoch}', name: selectedPet == newPetValue ? pet.text.trim() : selectedPet, breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed, age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0, notes: notes.text.trim()),
        ...extraPetNames.where((e) => e.text.trim().isNotEmpty).map((e) => CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}-${extraPetNames.indexOf(e)}', name: e.text.trim())),
      ],
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = data.bookings.any((booking) => booking.id == initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: DateTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final charge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : selectedBillingPlan == 'temporary' ? 0
          : (int.tryParse(fee.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: 'finance-${DateTime.now().microsecondsSinceEpoch}',
              title: savedCustomer.name,
              amount: received,
              date: DateTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await data.saveCustomerBundle(
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (initialPayment != null) FinanceData.notifyExternalCloudWrite();
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await data.load(); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, address, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _field(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)));

Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));


).hasMatch(addressPin.text.trim())) {
      return hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.';
    }
    if (extraPetNames.any((controller) => controller.text.trim().isEmpty)) {
      return hi ? 'हर पेट का नाम भरें।' : 'Enter each additional pet name.';
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (fee.text.trim().isEmpty || feeValue == null || feeValue < 0) {
      return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : 0;
      if (initialPaymentStatus == 'paid' && expectedCharge > 0 && !manualPaymentAmount && receivedAmount != expectedCharge) {
        return hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.';
      }
      if (initialPaymentStatus == 'advance' && expectedCharge > 0 && receivedAmount >= expectedCharge) {
        return hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.';
      }
    }
    if (days.isEmpty) return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
    if ((selectedSession != 'evening' && !validTime(morning)) ||
        (selectedSession == 'evening' && !validTime(evening)) ||
        (selectedSession == 'both' && !validTime(evening))) {
      return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
    }
    if ((selectedAge == customAgeValue && age.text.trim().isEmpty) ||
        ageValue == null || ageValue < 0 ||
        durationValue == null || durationValue <= 0) {
      return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
          : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम *' : 'Customer name *'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              hint: Text(hi ? 'एरिया चुनें' : 'Select area'),
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = '2999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = '1999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = '75'; days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999' : selectedBillingPlan == 'monthly_once' ? '1999' : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                          : selectedBillingPlan == 'monthly_once' ? '1999'
                          : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                              : selectedBillingPlan == 'monthly_once' ? '1999'
                              : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea, addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk session'}: ${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? 'customer-' + DateTime.now().microsecondsSinceEpoch.toString();
    final previousBookings = old == null ? <WalkBooking>[] : data.bookings
        .where((booking) => booking.customerId == savedCustomerId).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : 'legacy-$savedCustomerId';
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea, addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea, addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: [
        CustomerPet(id: old?.customerPets.first.id ?? 'pet-${DateTime.now().microsecondsSinceEpoch}', name: selectedPet == newPetValue ? pet.text.trim() : selectedPet, breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed, age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0, notes: notes.text.trim()),
        ...extraPetNames.where((e) => e.text.trim().isNotEmpty).map((e) => CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}-${extraPetNames.indexOf(e)}', name: e.text.trim())),
      ],
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = data.bookings.any((booking) => booking.id == initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: DateTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final charge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : selectedBillingPlan == 'temporary' ? 0
          : (int.tryParse(fee.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: 'finance-${DateTime.now().microsecondsSinceEpoch}',
              title: savedCustomer.name,
              amount: received,
              date: DateTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await data.saveCustomerBundle(
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (initialPayment != null) FinanceData.notifyExternalCloudWrite();
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await data.load(); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _field(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)));

Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));


).hasMatch(phone.text.trim())) {
      return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
    }
    if (addressFlat.text.trim().isEmpty || addressSociety.text.trim().isEmpty || addressCity.text.trim().isEmpty) {
      return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
    }
    if (extraPetNames.any((controller) => controller.text.trim().isEmpty)) {
      return hi ? 'हर पेट का नाम भरें।' : 'Enter each additional pet name.';
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (fee.text.trim().isEmpty || feeValue == null || feeValue < 0) {
      return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : 0;
      if (initialPaymentStatus == 'paid' && expectedCharge > 0 && !manualPaymentAmount && receivedAmount != expectedCharge) {
        return hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.';
      }
      if (initialPaymentStatus == 'advance' && expectedCharge > 0 && receivedAmount >= expectedCharge) {
        return hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.';
      }
    }
    if (days.isEmpty) return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
    if ((selectedSession != 'evening' && !validTime(morning)) ||
        (selectedSession == 'evening' && !validTime(evening)) ||
        (selectedSession == 'both' && !validTime(evening))) {
      return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
    }
    if ((selectedAge == customAgeValue && age.text.trim().isEmpty) ||
        ageValue == null || ageValue < 0 ||
        durationValue == null || durationValue <= 0) {
      return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
          : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = '2999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = '1999'; selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = '75'; days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999' : selectedBillingPlan == 'monthly_once' ? '1999' : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                          : selectedBillingPlan == 'monthly_once' ? '1999'
                          : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = selectedBillingPlan == 'monthly_both' ? '2999'
                              : selectedBillingPlan == 'monthly_once' ? '1999'
                              : selectedBillingPlan == 'temporary' ? '75' : fee.text;
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea, addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                      ].join('\\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(hi ? 'सेव करें' : 'Save'),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? 'customer-' + DateTime.now().microsecondsSinceEpoch.toString();
    final previousBookings = old == null ? <WalkBooking>[] : data.bookings
        .where((booking) => booking.customerId == savedCustomerId).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : 'legacy-$savedCustomerId';
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea, addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea, addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: [
        CustomerPet(id: old?.customerPets.first.id ?? 'pet-${DateTime.now().microsecondsSinceEpoch}', name: selectedPet == newPetValue ? pet.text.trim() : selectedPet, breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed, age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0, notes: notes.text.trim()),
        ...extraPetNames.where((e) => e.text.trim().isNotEmpty).map((e) => CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}-${extraPetNames.indexOf(e)}', name: e.text.trim())),
      ],
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = data.bookings.any((booking) => booking.id == initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: DateTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final charge = selectedBillingPlan == 'monthly_both' ? 2999
          : selectedBillingPlan == 'monthly_once' ? 1999
          : selectedBillingPlan == 'temporary' ? 0
          : (int.tryParse(fee.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: 'finance-${DateTime.now().microsecondsSinceEpoch}',
              title: savedCustomer.name,
              amount: received,
              date: DateTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await data.saveCustomerBundle(
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (initialPayment != null) FinanceData.notifyExternalCloudWrite();
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await data.load(); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, address, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _field(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)));

Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));


