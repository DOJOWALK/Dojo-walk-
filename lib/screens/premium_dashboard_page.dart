import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';
import 'app_pages.dart';
import 'calendar_page.dart';
import 'finance_page.dart';
import 'reports_page.dart';
import 'backup_page.dart';

const _orange = Color(0xFFF47B20);
const _ink = Color(0xFF202536);

class PremiumDashboardPage extends StatelessWidget {
  const PremiumDashboardPage({super.key, required this.data, required this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final today = data.upcoming(daysAhead: 1);
    final active = data.customers.where((c) => c.active).length;
    final completed = data.walks.where((w) => w.finishedAt != null).length;
    final distance = data.walks.fold<double>(0, (sum, w) => sum + w.distanceMeters);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_orange, Color(0xFFFF9A36)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: _orange.withOpacity(.20), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hi ? 'नमस्ते! आपका दिन शानदार हो' : 'Hello! Ready for a great day?',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(hi ? 'अपने ग्राहकों और वॉक को आसानी से मैनेज करें।' : 'Manage your customers and walks with ease.',
              style: const TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _orange, padding: const EdgeInsets.symmetric(vertical: 13)),
              onPressed: data.activeWalk != null ? null : today.isEmpty ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(data: data))) : () => _confirmAndStart(context, today.first.customer, today.first.at, start),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(data.activeWalk != null ? (hi ? 'पहले मौजूदा वॉक पूरी करें' : 'Finish current walk first') : today.isEmpty ? (hi ? 'शेड्यूल देखें' : 'View schedule') : (hi ? 'वॉक शुरू करें' : 'Start a walk')),
            )),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _metric(hi ? 'सक्रिय ग्राहक' : 'Active customers', '$active', Icons.people_alt_rounded)),
          const SizedBox(width: 10),
          Expanded(child: _metric(hi ? 'पूरी वॉक' : 'Completed walks', '$completed', Icons.pets_rounded)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _metric(hi ? 'कुल दूरी' : 'Total distance', '${(distance / 1000).toStringAsFixed(1)} km', Icons.route_rounded)),
          const SizedBox(width: 10),
          Expanded(child: _metric(hi ? 'बुकिंग' : 'Bookings', '${data.bookings.length}', Icons.event_note_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingsPage(data: data))))),
        ]),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(hi ? 'आज का शेड्यूल' : "Today's schedule", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(data: data))),
            child: Text(hi ? 'सभी देखें' : 'View all', style: const TextStyle(color: _orange))),
        ]),
        if (data.activeWalk != null)
          Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0x1FF47B20), child: Icon(Icons.pets, color: _orange)),
            title: Text(data.activeWalk!.petName, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(hi ? 'लाइव वॉक जारी है' : 'Live walk in progress'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LiveWalkPage(data: data))),
          )),
        if (today.isEmpty) _emptySchedule(hi ? 'आज कोई वॉक शेड्यूल नहीं है' : 'No walks scheduled for today')
        else ...today.map((item) => Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0x1FF47B20), child: Icon(Icons.pets, color: _orange)),
            title: Text(item.customer.petName, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${item.customer.name} • ${formatClock(item.at)}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _ScheduledWalkDetailsPage(customer: item.customer, at: item.at, start: start, walkAlreadyActive: data.activeWalk != null))),
          ),
        )),
        const SizedBox(height: 12),
        Text(hi ? 'क्विक एक्सेस' : 'Quick access', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.7,
          children: [
            _quick(context, hi ? 'रिपोर्ट' : 'Reports', Icons.bar_chart_rounded, () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsPage(data: data)))),
            _quick(context, hi ? 'पेमेंट और खर्च' : 'Payments', Icons.account_balance_wallet_outlined, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FinancePage()))),
            _quick(context, hi ? 'कैलेंडर' : 'Calendar', Icons.calendar_month_rounded, () => Navigator.push(context, MaterialPageRoute(builder: (_) => CalendarPage(data: data)))),
            _quick(context, hi ? 'बैकअप' : 'Backup', Icons.cloud_upload_outlined, () => Navigator.push(context, MaterialPageRoute(builder: (_) => BackupPage(data: data)))),
          ],
        ),
      ],
    );
  }

  Widget _metric(String label, String value, IconData icon, {VoidCallback? onTap}) => Card(
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(18), child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0x1FF47B20), borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: _orange)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _ink)),
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ])),
    ]))),
  );

  Widget _quick(BuildContext context, String label, IconData icon, VoidCallback onTap) => Card(
    child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [Icon(icon, color: _orange), const SizedBox(width: 9), Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))) ]),
    )),
  );

  Widget _emptySchedule(String message) => Card(child: Padding(
    padding: const EdgeInsets.all(20),
    child: Row(children: [const Icon(Icons.event_available, color: _orange), const SizedBox(width: 12), Expanded(child: Text(message))]),
  ));
}


class _ScheduledWalkDetailsPage extends StatelessWidget {
  const _ScheduledWalkDetailsPage({required this.customer, required this.at, required this.start, required this.walkAlreadyActive});
  final WalkCustomer customer;
  final DateTime at;
  final void Function(WalkCustomer, DateTime) start;
  final bool walkAlreadyActive;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'वॉक की जानकारी' : 'Walk details')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CircleAvatar(radius: 28, backgroundColor: Color(0x1FF47B20),
              child: Icon(Icons.pets, color: _orange, size: 30)),
            const SizedBox(height: 12),
            Text(customer.petName.isEmpty ? customer.name : customer.petName,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 6),
            Text(customer.name, style: const TextStyle(fontSize: 15)),
            const Divider(height: 28),
            _detail(hi ? 'तारीख और समय' : 'Date & time', formatDateTime(at)),
            _detail(hi ? 'फोन' : 'Phone', customer.phone),
            _detail(hi ? 'पता' : 'Address', customer.address),
            _detail(hi ? 'अवधि' : 'Duration', '${customer.durationMinutes} min'),
            _detail(hi ? 'फीस' : 'Fee', '₹${customer.fee}'),
          ],
        ))),
        const SizedBox(height: 18),
        if (walkAlreadyActive) Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(hi ? 'पहले चल रही वॉक पूरी करें। उसके बाद नई वॉक शुरू कर पाएँगे।' : 'Finish the active walk before starting a new one.',
            style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
        ),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _orange, padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: walkAlreadyActive ? null : () => _confirmAndStart(context, customer, at, start, closeDetails: true),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(hi ? 'वॉक शुरू करें' : 'Start Walk'),
        )),
      ]),
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: const TextStyle(color: Colors.black54))),
      Expanded(child: Text(value.isEmpty ? '-' : value)),
    ]),
  );
}


Future<void> _confirmAndStart(
  BuildContext context,
  WalkCustomer customer,
  DateTime at,
  void Function(WalkCustomer, DateTime) start, {
  bool closeDetails = false,
}) async {
  final hi = Localizations.localeOf(context).languageCode == 'hi';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(hi ? 'वॉक शुरू करें?' : 'Start this walk?'),
      content: Text(hi
          ? '${customer.petName.isEmpty ? customer.name : customer.petName} की वॉक अभी शुरू होगी। क्या आप जारी रखना चाहते हैं?'
          : 'The walk for ${customer.petName.isEmpty ? customer.name : customer.petName} will start now. Do you want to continue?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(hi ? 'नहीं, वापस जाएँ' : 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _orange),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(hi ? 'हाँ, शुरू करें' : 'Yes, start'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;
  if (closeDetails) Navigator.pop(context);
  start(customer, at);
}
