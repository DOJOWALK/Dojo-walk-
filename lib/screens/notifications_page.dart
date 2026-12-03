import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';
import 'walk_details_page.dart';

const _orange = Color(0xFFF47B20);

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: data,
      builder: (context, _) {
        final hi = Localizations.localeOf(context).languageCode == 'hi';
        final active = data.activeWalk;
        final alerts = data.walks.where((walk) {
          if (walk.status == 'missed') return true;
          return walk.status == 'completed' &&
              walk.startedAt.isAfter(walk.scheduledAt.add(walkLateThreshold));
        }).toList()..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
        final activeIsLate = active != null &&
            active.startedAt.isAfter(active.scheduledAt.add(walkLateThreshold));
        return Scaffold(
          appBar: AppBar(title: Text(hi ? 'जरूरी अलर्ट' : 'Important alerts')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (activeIsLate) ...[
              _sectionTitle(context, hi ? 'लेट वॉक' : 'Late walk'),
              Card(child: ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0x22F47B20), child: Icon(Icons.warning_amber_rounded, color: _orange)),
                title: Text(active.petName.isEmpty ? active.customerName : active.petName),
                subtitle: Text(hi ? 'वॉक निर्धारित समय से 5 मिनट से ज्यादा देर से शुरू हुई।' : 'Walk started more than 5 minutes after its scheduled time.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: active))),
              )),
            ],
            _sectionTitle(context, hi ? 'मिस्ड और लेट वॉक' : 'Missed and late walks'),
            if (alerts.isEmpty && !activeIsLate)
              _empty(hi ? 'अभी कोई जरूरी अलर्ट नहीं है।' : 'No important alerts right now.')
            else
              ...alerts.map((walk) {
                final missed = walk.status == 'missed';
                return Card(child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: missed ? const Color(0x22E53935) : const Color(0x22F47B20),
                    child: Icon(missed ? Icons.error_outline : Icons.warning_amber_rounded, color: missed ? Colors.red : _orange),
                  ),
                  title: Text('${walk.petName.isEmpty ? walk.customerName : walk.petName} • ${missed ? (hi ? 'मिस्ड वॉक' : 'Missed Walk') : (hi ? 'लेट वॉक' : 'Late Walk')}'),
                  subtitle: Text('${walk.customerName} • ${formatDateTime(walk.scheduledAt)}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: walk))),
                ));
              }),
            const SizedBox(height: 12),
            Text(hi ? 'यहाँ केवल जरूरी अलर्ट दिखते हैं। ग्राहक जोड़ने, बुकिंग बनाने और सामान्य वॉक अपडेट की नोटिफिकेशन नहीं दिखाई जाती।' : 'Only important alerts appear here. Customer creation, new bookings and routine walk updates are not shown.', style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
      },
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
