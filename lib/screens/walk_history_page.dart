import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../data/app_repository.dart';
import '../data/walk_status_engine.dart';
import '../utils/time_format.dart';
import 'walk_details_page.dart';
import '../utils/booking_walk_design.dart';
import '../utils/business_time.dart';

class WalkHistoryPage extends StatefulWidget {
  const WalkHistoryPage({super.key, required this.data, required this.start, this.initialFilter = 'all'});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;
  final String initialFilter;
  @override
  State<WalkHistoryPage> createState() => _WalkHistoryPageState();
}

class _WalkHistoryPageState extends State<WalkHistoryPage> {
  late DateTime weekStart, selectedDay;
  String filter = 'all';
  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(BusinessTime.now());
    weekStart = today.subtract(Duration(days: today.weekday - 1));
    selectedDay = today;
    filter = widget.initialFilter;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    body: AnimatedBuilder(
    animation: widget.data,
    builder: (context, _) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      final weekEnd = weekStart.add(const Duration(days: 7));
      final now = BusinessTime.now();
      // Keep a scheduled walk visible throughout its session start window,
      // including the Late grace period after its scheduled time.
      final upcoming = widget.data.upcoming(daysAhead: 370, includePreviousDayStartWindow: true).where((e) =>
        !isWalkStartWindowExpired(e.at, now) &&
        !e.at.isBefore(weekStart) && e.at.isBefore(weekEnd)).toList();
      final records = AppRepository.instance.walkRecordsScheduledBetween(
        widget.data,
        startInclusive: weekStart,
        endExclusive: weekEnd,
        finishedOnly: true,
      );
      final dayUpcoming = upcoming.where((e) => DateUtils.isSameDay(e.at, selectedDay)).toList()
        ..sort((a,b) => a.at.compareTo(b.at));
      final dayRecords = records.where((w) => DateUtils.isSameDay(w.scheduledAt, selectedDay)).toList()
        ..sort((a,b) => a.scheduledAt.compareTo(b.scheduledAt));
      final names = hi ? ['जनवरी','फ़रवरी','मार्च','अप्रैल','मई','जून','जुलाई','अगस्त','सितंबर','अक्टूबर','नवंबर','दिसंबर']
        : ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      final end = weekEnd.subtract(const Duration(days: 1));
      final range = weekStart.month == end.month
        ? '${weekStart.day}–${end.day} ${names[end.month-1]} ${end.year}'
        : '${weekStart.day} ${names[weekStart.month-1]} – ${end.day} ${names[end.month-1]} ${end.year}';
      final days = hi ? ['सोम','मंगल','बुध','गुरु','शुक्र','शनि','रवि'] : ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
      final filters = [
        ('all', hi ? 'सभी' : 'All'), ('upcoming', hi ? 'आगामी वॉक' : 'Upcoming Walk'),
        (WalkStatusEngine.completedStatus, hi ? 'पूरी हुई' : 'Completed Walk'), (WalkStatusEngine.missedStatus, 'Missed Walk'),
        ('unavailable', hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer Unavailable'),
      ];
      final shownUpcoming = filter == 'all' || filter == 'upcoming' ? dayUpcoming : [];
      bool isMissed(WalkRecord walk) =>
        WalkStatusEngine.isMissed(walk.status);
      bool isUnavailable(WalkRecord walk) =>
        WalkStatusEngine.isUnavailable(walk.customerUnavailable, walk.status);
      bool isCompleted(WalkRecord walk) =>
        WalkStatusEngine.isCompleted(
          finishedAt: walk.finishedAt,
          status: walk.status,
          customerUnavailable: walk.customerUnavailable,
        );

      final shownRecords = dayRecords.where((w) {
        switch (filter) {
          case 'upcoming':
            return false;
          case WalkStatusEngine.completedStatus:
            return isCompleted(w);
          case WalkStatusEngine.missedStatus:
            return isMissed(w);
          case 'unavailable':
            return isUnavailable(w);
          default:
            return true;
        }
      }).toList();
      return ListView(padding: BookingWalkDesign.pagePadding, children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 8), child: Text(
            hi ? 'वॉक हिस्ट्री' : 'Dog Walk History',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
          Row(children: [
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() { weekStart = weekStart.subtract(const Duration(days: 7)); selectedDay = weekStart; })),
            Expanded(child: Center(child: Text(range, style: const TextStyle(fontWeight: FontWeight.w800)))),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: hi ? 'तारीख चुनें' : 'Choose date',
              icon: const Icon(Icons.calendar_month_rounded),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: selectedDay,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  helpText: hi ? 'वॉक की तारीख चुनें' : 'Select walk date',
                );
                if (picked != null && mounted) {
                  setState(() {
                    selectedDay = DateUtils.dateOnly(picked);
                    weekStart = selectedDay.subtract(Duration(days: selectedDay.weekday - 1));
                  });
                }
              },
            ),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_right),
              onPressed: () => setState(() { weekStart = weekStart.add(const Duration(days: 7)); selectedDay = weekStart; })),
          ]),
          Row(children: List.generate(7, (i) => Expanded(child: Center(child: Text(days[i],
            style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700)))))),
          const SizedBox(height: 5),
          Row(children: List.generate(7, (i) {
            final date = weekStart.add(Duration(days: i));
            final selected = DateUtils.isSameDay(date, selectedDay);
            final count = upcoming.where((e) => DateUtils.isSameDay(e.at, date)).length +
              records.where((w) => DateUtils.isSameDay(w.scheduledAt, date)).length;
            return Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: InkWell(
              borderRadius: BorderRadius.circular(9), onTap: () => setState(() => selectedDay = date),
              child: Container(height: 46, decoration: BoxDecoration(
                color: selected ? BookingWalkDesign.primary : Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: selected ? BookingWalkDesign.primary : Theme.of(context).dividerColor)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('${date.day}', style: TextStyle(fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : Theme.of(context).colorScheme.onSurface)),
                  const SizedBox(height: 2),
                  Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle,
                    color: count == 0 ? Colors.transparent : selected ? Colors.white : BookingWalkDesign.primary)),
                ]),
              ),
            )));
          })),
          const SizedBox(height: 10),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: filters.map((f) =>
            Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
              visualDensity: VisualDensity.compact, label: Text(f.$2, style: const TextStyle(fontSize: 11)),
              selected: filter == f.$1, onSelected: (_) => setState(() => filter = f.$1),
            ))).toList())),
          const SizedBox(height: 8),
          Text(hi ? '${selectedDay.day} ${names[selectedDay.month-1]} की वॉक' :
            'Walks on ${names[selectedDay.month-1]} ${selectedDay.day}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          if (shownUpcoming.isEmpty && shownRecords.isEmpty)
            Card(child: Padding(padding: const EdgeInsets.all(15),
              child: Text(hi ? 'इस दिन कोई वॉक रिकॉर्ड नहीं है।' : 'No walk records for this day.'))),
          ...shownUpcoming.map((e) => Card(child: ListTile(dense: true,
            leading: const CircleAvatar(radius: 18, backgroundColor: Color(0x1FF47B20),
              child: Icon(Icons.pets, size: 18, color: BookingWalkDesign.primary)),
            title: Text(e.customer.petName.isEmpty ? e.customer.name : e.customer.petName),
            subtitle: Text('${e.customer.name}\nBooking ID: ${e.customer.bookingId.isEmpty ? '-' : e.customer.bookingId} • Customer ID: ${e.customer.id}\n${e.at.day.toString().padLeft(2, '0')}/${e.at.month.toString().padLeft(2, '0')}/${e.at.year} • ${formatClock(e.at)} • ${e.customer.durationMinutes} min\n${isWalkLate(e.at, now) ? (hi ? 'लेट' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled')}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
              customer: e.customer, at: e.at, data: widget.data, start: widget.start)))))),
          ...shownRecords.map((w) {
            final missed = isMissed(w);
            final unavailable = isUnavailable(w);
            final rescheduled = w.status == WalkStatusEngine.rescheduledStatus;
            final color = missed ? Colors.red : unavailable || rescheduled ? Colors.deepOrange : Colors.green;
            final status = missed ? 'Missed Walk' : rescheduled ? 'Covered by Make-up Walk' : unavailable ? 'Customer Unavailable' : 'Completed Walk';
            final rescheduledFor = w.rescheduledFor;
            final weekdayNames = hi ? ['सोम','मंगल','बुध','गुरु','शुक्र','शनि','रवि'] : ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
            final rescheduleInfo = rescheduled && rescheduledFor != null
                ? '\n${hi ? 'Make-up वॉक' : 'Make-up scheduled'}: ${weekdayNames[rescheduledFor.weekday - 1]}, ${rescheduledFor.day.toString().padLeft(2, '0')}/${rescheduledFor.month.toString().padLeft(2, '0')}/${rescheduledFor.year} • ${formatClock(rescheduledFor)}'
                : '';
            final duration = w.durationSeconds > 0 ? '${w.durationSeconds ~/ 60} min' : '—';
            return Card(child: ListTile(dense: true,
              leading: CircleAvatar(radius: 18, backgroundColor: color.withOpacity(.12),
                child: Icon(missed ? Icons.event_busy : rescheduled ? Icons.event_available_outlined : unavailable ? Icons.person_off_outlined : Icons.check_circle_outline,
                  size: 18, color: color)),
              title: Text(w.petName.isEmpty ? w.customerName : w.petName),
              subtitle: Text(
                missed || unavailable || rescheduled
                  ? 'Walk ID: ${w.id} • Booking ID: ${w.bookingId.isEmpty ? '-' : w.bookingId}\nCustomer ID: ${w.customerId}\n${w.scheduledAt.day.toString().padLeft(2, '0')}/${w.scheduledAt.month.toString().padLeft(2, '0')}/${w.scheduledAt.year} • ${formatClock(w.scheduledAt)} • ${status}$rescheduleInfo'
                  : 'Walk ID: ${w.id} • Booking ID: ${w.bookingId.isEmpty ? '-' : w.bookingId}\nCustomer ID: ${w.customerId}\n${w.scheduledAt.day.toString().padLeft(2, '0')}/${w.scheduledAt.month.toString().padLeft(2, '0')}/${w.scheduledAt.year} • ${formatClock(w.scheduledAt)} • ${duration}\n${hi ? 'शुरू' : 'Started'}: ${formatClock(w.startedAt)} – ${formatClock(w.finishedAt ?? w.startedAt)} • ${status}'
              ),
              isThreeLine: true, trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: w, data: widget.data)))));
          }),
        ]);
    },
  ),
  );
}
