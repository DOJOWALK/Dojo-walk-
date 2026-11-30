import 'package:flutter/material.dart';
import '../data/app_data.dart';

class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final completed = data.walks.where((w) => w.finishedAt != null).toList();
    final totalSeconds = completed.fold<int>(0, (sum, w) => sum + w.durationSeconds);
    final totalMeters = completed.fold<double>(0, (sum, w) => sum + w.distanceMeters);
    final today = DateUtils.dateOnly(DateTime.now());
    final todayWalks = completed.where((w) => DateUtils.isSameDay(w.startedAt, today)).length;
    final monthWalks = completed.where((w) => w.startedAt.year == today.year && w.startedAt.month == today.month).length;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'रिपोर्ट और विश्लेषण' : 'Reports & Analytics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(hi ? 'आपकी वॉक का सारांश' : 'Your walking summary',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          _MetricCard(icon: Icons.check_circle_outline, title: hi ? 'कुल पूरी वॉक' : 'Completed walks', value: completed.length.toString()),
          _MetricCard(icon: Icons.today_outlined, title: hi ? 'आज की वॉक' : "Today's walks", value: todayWalks.toString()),
          _MetricCard(icon: Icons.calendar_month_outlined, title: hi ? 'इस महीने की वॉक' : 'Walks this month', value: monthWalks.toString()),
          _MetricCard(icon: Icons.route_outlined, title: hi ? 'कुल रिकॉर्ड दूरी' : 'Total recorded distance', value: '${(totalMeters / 1000).toStringAsFixed(2)} km'),
          _MetricCard(icon: Icons.timer_outlined, title: hi ? 'कुल वॉक समय' : 'Total walk time', value: '${hours}h ${minutes}m'),
          const SizedBox(height: 12),
          Text(hi ? 'ध्यान दें' : 'Note', style: Theme.of(context).textTheme.titleMedium),
          Text(hi
            ? 'दूरी GPS रिकॉर्ड से आती है। कमाई और खर्च की रिपोर्ट तब जोड़ी जाएगी जब पेमेंट और खर्च मॉड्यूल उपलब्ध होंगे।'
            : 'Distance is calculated from recorded GPS points. Earnings and expense reporting will be added with the payment and expense modules.'),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.icon, required this.title, required this.value});
  final IconData icon;
  final String title;
  final String value;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon, color: const Color(0xFFF47B20), size: 28),
      title: Text(title),
      trailing: Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    ),
  );
}
