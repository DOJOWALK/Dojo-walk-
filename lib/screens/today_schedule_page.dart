import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';\nimport '../utils/booking_walk_design.dart';
import 'walk_details_page.dart';
import '../utils/booking_walk_design.dart';

class TodaySchedulePage extends StatelessWidget {
  const TodaySchedulePage({super.key, required this.data, required this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: data,
    builder: (context, _) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      final now = DateTime.now();
      final today = data.upcoming(daysAhead: 1, includePreviousDayStartWindow: true)
        .where((e) => !isWalkStartWindowExpired(e.at, now))
        .toList()
        ..sort((a,b) => a.at.compareTo(b.at));
      return Scaffold(
        appBar: AppBar(title: Text(hi ? 'आज का शेड्यूल' : "Today's Schedule")),
        body: today.isEmpty
          ? Center(child: Text(hi ? 'आज कोई आगामी वॉक नहीं है।' : 'No upcoming walks scheduled for today.'))
          : ListView(padding: BookingWalkDesign.pagePadding, children: [
              Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 8), child: Row(children: [
                Expanded(child: Text(hi ? 'आगामी वॉक' : 'Upcoming Walks',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                Text('${now.day}/${now.month}/${now.year}', style: Theme.of(context).textTheme.labelMedium),
              ])),
              ...today.map((e) => Card(child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                leading: const CircleAvatar(radius: 20, backgroundColor: Color(0x1FF47B20),
                  child: Icon(Icons.pets, color: BookingWalkDesign.primary)),
                title: Text(e.customer.petName.isEmpty ? e.customer.name : e.customer.petName,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${e.customer.name}\n${e.at.day.toString().padLeft(2, '0')}/${e.at.month.toString().padLeft(2, '0')}/${e.at.year} • ${formatClock(e.at)} • ${e.customer.durationMinutes} min'),
                trailing: isWalkLate(e.at, now) && !isWalkStartWindowExpired(e.at, now)
                  ? Chip(label: Text(hi ? 'लेट' : 'Late'),
                      backgroundColor: Colors.deepOrange.withOpacity(.12),
                      labelStyle: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w700))
                  : const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
                  customer: e.customer, at: e.at, data: data, start: start)))))),
            ]),
      );
    },
  );
}
