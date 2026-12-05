import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';
import 'walk_details_page.dart';
import '../utils/booking_walk_design.dart';
import '../utils/business_time.dart';
import '../data/app_repository.dart';

class TodaySchedulePage extends StatelessWidget {
  const TodaySchedulePage({super.key, required this.data, required this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: data,
    builder: (context, _) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      final now = BusinessTime.now();
      final today = AppRepository.instance.scheduledWalks(
        data, daysAhead: 1, includePreviousDayStartWindow: true, now: now,
      );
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
                subtitle: Text('${e.customer.name}${e.customer.isMakeUp ? '\nMake-up Walk • ' + (hi ? 'छूटी वॉक' : 'For missed walk') + (e.customer.makeUpFor == null ? '' : ': ${e.customer.makeUpFor!.day}/${e.customer.makeUpFor!.month}/${e.customer.makeUpFor!.year}') : ''}\nBooking ID: ${e.customer.bookingId.isEmpty ? '-' : e.customer.bookingId} • Customer ID: ${e.customer.id}\n${e.at.day.toString().padLeft(2, '0')}/${e.at.month.toString().padLeft(2, '0')}/${e.at.year} • ${formatClock(e.at)} • ${e.customer.durationMinutes} min'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isWalkLate(e.at, now) ? (hi ? 'लेट' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled')),
                    backgroundColor: isWalkLate(e.at, now) ? Colors.deepOrange.withOpacity(.12) : BookingWalkDesign.softPrimary,
                    labelStyle: TextStyle(color: isWalkLate(e.at, now) ? Colors.deepOrange : BookingWalkDesign.primary, fontWeight: FontWeight.w700),
                  ),
                  Text(hi ? 'वॉक चुनें' : 'Select walk',
                    style: const TextStyle(fontSize: 10, color: BookingWalkDesign.primary, fontWeight: FontWeight.w800)),
                ]),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
                  customer: e.customer, at: e.at, data: data, start: start)))))),
            ]),
      );
    },
  );
}
