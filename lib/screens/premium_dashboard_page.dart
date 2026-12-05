import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../data/app_repository.dart';
import '../utils/time_format.dart';
import 'app_pages.dart';
import 'walk_details_page.dart';
import 'today_schedule_page.dart';
import 'walk_history_page.dart';
import '../utils/booking_walk_design.dart';
import '../utils/business_time.dart';

const _orange = BookingWalkDesign.primary;

class PremiumDashboardPage extends StatelessWidget {
  const PremiumDashboardPage({super.key, required this.data, required this.start});
  final AppData data;
  final void Function(WalkCustomer, DateTime) start;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final today = AppRepository.instance.scheduledWalks(
      data, daysAhead: 1, excludeExpired: false,
    );
    final todayDate = DateUtils.dateOnly(BusinessTime.now());
    final active = AppRepository.instance.activeCustomers(data).length;
    final completedToday = AppRepository.instance.completedWalksFinishedOnDay(data, todayDate);
    final missedToday = AppRepository.instance.missedWalksOnDay(data, todayDate).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: BookingWalkDesign.secondary,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: _orange.withOpacity(.20), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hi ? 'नमस्ते! आपका दिन शानदार हो' : 'Hello! Ready for a great day?',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(hi ? 'अपने ग्राहकों और वॉक को आसानी से मैनेज करें।' : 'Manage your customers and walks with ease.',
              style: const TextStyle(color: Colors.white, fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _metric(context, hi ? 'आज की वॉक' : "Today's walks", '${today.length}', Icons.calendar_today_rounded, iconColor: _orange, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TodaySchedulePage(data: data, start: start))))),
          const SizedBox(width: 10),
          Expanded(child: _metric(context, hi ? 'आज पूरी हुई' : 'Completed today', '$completedToday', Icons.check_circle_rounded, iconColor: BookingWalkDesign.success, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkHistoryPage(data: data, start: start, initialFilter: 'completed'))))),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _metric(context, hi ? 'सक्रिय ग्राहक' : 'Active customers', '$active', Icons.people_alt_rounded, iconColor: BookingWalkDesign.secondary, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomersPage(data: data, showAppBar: true, initialFilter: 'active'))))),
          const SizedBox(width: 10),
          Expanded(child: _metric(context, hi ? 'आज छूटी वॉक' : 'Missed today', '$missedToday', Icons.event_busy_rounded, iconColor: BookingWalkDesign.danger, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkHistoryPage(data: data, start: start, initialFilter: 'missed'))))),
        ]),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(hi ? 'आज का शेड्यूल' : "Today's schedule", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TodaySchedulePage(data: data, start: start))),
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
            title: Text(item.customer.petName.isEmpty ? item.customer.name : item.customer.petName,
              style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${item.customer.name} • ${formatClock(item.at)} • ${item.customer.durationMinutes} min'),
            trailing: TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
                customer: item.customer, at: item.at, data: data, start: start))),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(hi ? 'चुनें' : 'Select'),
            ),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
              customer: item.customer, at: item.at, data: data, start: start))),
          ),
        )),

      ],
    );
  }

  Widget _metric(BuildContext context, String label, String value, IconData icon, {Color iconColor = _orange, VoidCallback? onTap}) => SizedBox(
    height: 88,
    child: Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 21),
            ),
            const SizedBox(width: 9),
            Expanded(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
                const SizedBox(height: 2),
                Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, height: 1.1, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            )),
          ]),
        ),
      ),
    ),
  );

  Widget _emptySchedule(String message) => Card(child: Padding(
    padding: const EdgeInsets.all(20),
    child: Row(children: [const Icon(Icons.event_available, color: _orange), const SizedBox(width: 12), Expanded(child: Text(message))]),
  ));
}
