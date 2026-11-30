import 'package:flutter/material.dart';
import '../data/app_data.dart';
import 'walk_details_page.dart';
import 'app_pages.dart' show LiveWalkPage;

const _orange = Color(0xFFF47B20);

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final upcoming = data.upcoming(daysAhead: 7);
    final recent = data.walks.take(10).toList();
    final active = data.activeWalk;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'नोटिफिकेशन' : 'Notifications')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (active != null) ...[
          _sectionTitle(context, hi ? 'अभी चल रही वॉक' : 'Active walk'),
          Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0x2228A745), child: Icon(Icons.directions_walk, color: Colors.green)),
            title: Text(active.petName.isEmpty ? active.customerName : active.petName),
            subtitle: Text(hi ? 'वॉक अभी जारी है' : 'Walk is currently in progress'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LiveWalkPage(data: data))),
          )),
        ],
        _sectionTitle(context, hi ? 'आने वाली वॉक रिमाइंडर' : 'Upcoming walk reminders'),
        if (upcoming.isEmpty) _empty(hi ? 'अगले 7 दिनों में कोई आगामी वॉक नहीं है।' : 'No upcoming walks in the next 7 days.')
        else ...upcoming.map((item) {
          final at = item.at;
          final date = DateUtils.isSameDay(at, DateTime.now()) ? (hi ? 'आज' : 'Today') : '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')}';
          final time = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
          return Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0x22F47B20), child: Icon(Icons.notifications_active_outlined, color: _orange)),
            title: Text(item.customer.petName.isEmpty ? item.customer.name : item.customer.petName),
            subtitle: Text('${item.customer.name} • $date • $time'),
            trailing: const Icon(Icons.schedule, color: _orange),
          ));
        }),
        const SizedBox(height: 12),
        _sectionTitle(context, hi ? 'हाल की पूरी हुई वॉक' : 'Recent completed walks'),
        if (recent.isEmpty) _empty(hi ? 'पूरी हुई वॉक की सूचना यहाँ दिखाई देगी।' : 'Completed walk updates will appear here.')
        else ...recent.map((walk) => Card(child: ListTile(
          leading: const CircleAvatar(backgroundColor: Color(0x2234A853), child: Icon(Icons.check_circle_outline, color: Colors.green)),
          title: Text('${walk.petName} • ${walk.customerName}'),
          subtitle: Text('${walk.startedAt.toLocal().toString().substring(0, 16)} • ${walk.durationSeconds ~/ 60} ${hi ? 'मिनट' : 'min'}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: walk))),
        ))),
        const SizedBox(height: 12),
        Text(hi ? 'ये रिमाइंडर ऐप के अंदर दिखते हैं। अभी लॉक स्क्रीन या ऐप बंद होने पर Push/फोन नोटिफिकेशन नहीं भेजे जाते।' : 'These reminders appear inside the app. Push or lock-screen notifications are not sent when the app is closed.', style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
  );

  Widget _empty(String text) => Card(child: Padding(
    padding: const EdgeInsets.all(18),
    child: Row(children: [const Icon(Icons.notifications_none, color: Colors.grey), const SizedBox(width: 12), Expanded(child: Text(text))]),
  ));
}
