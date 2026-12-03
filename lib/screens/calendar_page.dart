import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';
import 'walk_details_page.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, required this.data, this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime)? start;
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime month;
  DateTime? selected;
  String sessionFilter = 'all';
  String query = '';
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    month = DateTime(now.year, now.month);
    selected = DateUtils.dateOnly(now);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.data,
      builder: (context, _) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final first = DateTime(month.year, month.month, 1);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    // Show both pending recurring slots and saved walk records. The previous
    // calendar used upcoming() only, which intentionally removes recorded
    // slots and made completed/missed/unavailable walks disappear.
    final all = widget.data.upcoming(daysAhead: 370);
    final records = widget.data.walks.where((walk) => walk.finishedAt != null).toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final byDay = <DateTime, int>{};
    for (final item in all) {
      final key = DateUtils.dateOnly(item.at);
      if (key.year == month.year && key.month == month.month) {
        byDay[key] = (byDay[key] ?? 0) + 1;
      }
    }
    for (final walk in records) {
      final key = DateUtils.dateOnly(walk.scheduledAt);
      if (key.year == month.year && key.month == month.month) {
        byDay[key] = (byDay[key] ?? 0) + 1;
      }
    }
    bool matchesTime(DateTime at) => sessionFilter == 'all' ||
      (sessionFilter == 'morning' ? at.hour < 12 : at.hour >= 12);
    bool matchesQuery(String customer, String pet) {
      final q = query.trim().toLowerCase();
      return q.isEmpty || customer.toLowerCase().contains(q) || pet.toLowerCase().contains(q);
    }
    final chosen = selected == null ? <({WalkCustomer customer, DateTime at})>[] :
      all.where((e) => DateUtils.isSameDay(e.at, selected) &&
        matchesTime(e.at) && matchesQuery(e.customer.name, e.customer.petName)).toList();
    final chosenRecords = selected == null ? <WalkRecord>[] :
      records.where((walk) => DateUtils.isSameDay(walk.scheduledAt, selected) &&
        matchesTime(walk.scheduledAt) && matchesQuery(walk.customerName, walk.petName)).toList();
    chosen.sort((a, b) => a.at.compareTo(b.at));
    chosenRecords.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final labels = hi ? ['सोम','मंगल','बुध','गुरु','शुक्र','शनि','रवि'] : ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    final title = hi
      ? '${_monthsHi[month.month - 1]} ${month.year}'
      : '${_monthsEn[month.month - 1]} ${month.year}';
    return Scaffold(
      appBar: AppBar(
        title: Text(hi ? 'शेड्यूल' : 'Schedule'),
        actions: [TextButton(
          onPressed: () => setState(() {
            final now = DateTime.now();
            month = DateTime(now.year, now.month);
            selected = DateUtils.dateOnly(now);
            sessionFilter = 'all';
            query = '';
          }),
          child: Text(hi ? 'आज' : 'Today', style: const TextStyle(color: Colors.white)),
        )],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month - 1)), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Center(child: Text(title, style: Theme.of(context).textTheme.titleLarge))),
          IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month + 1)), icon: const Icon(Icons.chevron_right)),
        ]),
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.55),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            Expanded(child: _calendarStat(hi ? 'इस महीने' : 'This month',
              byDay.values.fold<int>(0, (sum, count) => sum + count), Icons.event_note_rounded)),
            const SizedBox(width: 12),
            Expanded(child: _calendarStat(hi ? 'चुना दिन' : 'Selected day',
              selected == null ? 0 : (byDay[selected!] ?? 0), Icons.today_rounded)),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: labels.map((e) => Expanded(child: Center(child: Text(e,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant))))).toList()),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: ((offset + days + 6) ~/ 7) * 7,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 6, crossAxisSpacing: 6),
          itemBuilder: (context, index) {
            final number = index - offset + 1;
            if (number < 1 || number > days) return const SizedBox.shrink();
            final date = DateTime(month.year, month.month, number);
            final count = byDay[date] ?? 0;
            final isSelected = selected != null && DateUtils.isSameDay(date, selected);
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => selected = date),
              child: Container(
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFF47B20) : Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isSelected ? const Color(0xFFF47B20) : Theme.of(context).dividerColor),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$number', style: TextStyle(fontWeight: FontWeight.w700, color: isSelected ? Colors.white : null)),
                  if (count > 0) Container(
                    margin: const EdgeInsets.only(top: 3),
                    width: 6, height: 6,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: isSelected ? Colors.white : const Color(0xFFF47B20)),
                  ),
                ]),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: (value) => setState(() => query = value),
          decoration: InputDecoration(
            hintText: hi ? 'ग्राहक या पेट खोजें' : 'Search customer or pet',
            prefixIcon: const Icon(Icons.search),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: Text(hi ? 'सभी' : 'All'), selected: sessionFilter == 'all', onSelected: (_) => setState(() => sessionFilter = 'all')),
          ChoiceChip(label: Text(hi ? 'सुबह' : 'Morning'), selected: sessionFilter == 'morning', onSelected: (_) => setState(() => sessionFilter = 'morning')),
          ChoiceChip(label: Text(hi ? 'शाम' : 'Evening'), selected: sessionFilter == 'evening', onSelected: (_) => setState(() => sessionFilter = 'evening')),
        ]),
        const SizedBox(height: 12),
        Text(selected == null ? (hi ? 'दिन चुनें' : 'Select a day') :
          (hi ? '${selected!.day} ${_monthsHi[selected!.month - 1]} की वॉक' : 'Walks on ${_monthsEn[selected!.month - 1]} ${selected!.day}'),
          style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (chosen.isEmpty && chosenRecords.isEmpty)
          Card(child: Padding(padding: const EdgeInsets.all(18), child: Text(hi ? 'इस दिन कोई वॉक रिकॉर्ड या शेड्यूल नहीं है।' : 'No walks or schedule entries on this day.'))),
        ...chosenRecords.map((walk) {
          final missed = walk.status == 'missed';
          final unavailable = walk.customerUnavailable || walk.status == 'owner_unavailable';
          final status = missed ? (hi ? 'Missed' : 'Missed')
            : unavailable ? (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer Unavailable')
            : (hi ? 'पूरी हुई' : 'Completed');
          final color = missed ? Colors.red : unavailable ? Colors.deepOrange : Colors.green;
          return Card(child: ListTile(
            leading: Icon(missed ? Icons.event_busy : unavailable ? Icons.person_off_outlined : Icons.check_circle_outline, color: color),
            title: Text(walk.petName.isEmpty ? walk.customerName : walk.petName),
            subtitle: Text('${walk.customerName} • ${formatClock(walk.scheduledAt)} • $status'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: walk, data: widget.data))),
          ));
        }),
        ...chosen.map((item) => Card(child: ListTile(
          leading: const Icon(Icons.pets, color: Color(0xFF475569)),
          title: Text(item.customer.petName.isEmpty ? item.customer.name : item.customer.petName),
          subtitle: Text('${item.customer.name} • ${formatClock(item.at)} • ${hi ? 'शेड्यूल्ड' : 'Scheduled'}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
            customer: item.customer, at: item.at, data: widget.data, start: widget.start,
          ))),
        ))),
      ]),
    );
      });
  }
}

Widget _calendarStat(String label, int count, IconData icon) => Row(children: [
  Icon(icon, size: 18, color: const Color(0xFFF47B20)),
  const SizedBox(width: 7),
  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('$count', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11, color: Colors.grey)),
  ])),
]);

const _monthsEn = ['January','February','March','April','May','June','July','August','September','October','November','December'];
const _monthsHi = ['जनवरी','फ़रवरी','मार्च','अप्रैल','मई','जून','जुलाई','अगस्त','सितंबर','अक्टूबर','नवंबर','दिसंबर'];
