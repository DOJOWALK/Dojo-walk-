import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';

class ScheduledWalkDetailsPage extends StatelessWidget {
  const ScheduledWalkDetailsPage({
    super.key,
    required this.customer,
    required this.at,
    required this.data,
    this.start,
    this.walkAlreadyActive = false,
  });

  final WalkCustomer customer;
  final DateTime at;
  final AppData data;
  final void Function(WalkCustomer, DateTime)? start;
  final bool walkAlreadyActive;

  WalkRecord? _record() {
    for (final walk in data.walks) {
      if (walk.customerId == customer.id &&
          walk.scheduledAt.year == at.year &&
          walk.scheduledAt.month == at.month &&
          walk.scheduledAt.day == at.day &&
          walk.scheduledAt.hour == at.hour &&
          walk.scheduledAt.minute == at.minute) return walk;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final petName = customer.petName.isEmpty ? customer.name : customer.petName;
    return AnimatedBuilder(
      animation: data,
      builder: (context, _) {
        final record = _record();
        final late = record == null && !DateTime.now().isBefore(at.add(const Duration(minutes: 5)));
        final status = record?.status == 'missed'
            ? (hi ? 'मिस्ड' : 'Missed')
            : record?.customerUnavailable == true || record?.status == 'owner_unavailable'
                ? (hi ? 'ओनर उपलब्ध नहीं' : 'Owner Unavailable')
                : record != null
                    ? (hi ? 'पूरी हुई' : 'Completed')
                    : walkAlreadyActive
                        ? (hi ? 'वॉक जारी है' : 'In Progress')
                        : late ? (hi ? 'लेट' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled');
        final statusColor = record?.status == 'missed' || late
            ? Colors.deepOrange
            : record?.customerUnavailable == true || record?.status == 'owner_unavailable'
                ? Colors.blueGrey : Colors.green;
        final canChange = record == null && !walkAlreadyActive;
        final canReschedule = record?.status == 'missed';
        return Scaffold(
          appBar: AppBar(
            title: Text(hi ? 'शेड्यूल वॉक की जानकारी' : 'Scheduled Walk Details'),
            actions: [
              if (canChange || canReschedule)
                PopupMenuButton<String>(
                  tooltip: hi ? 'वॉक स्टेटस बदलें' : 'Change walk status',
                  onSelected: (value) async {
                    try {
                      if (value == 'unavailable') {
                        await data.markCustomerUnavailable(customer, at,
                            hi ? 'मालिक उपलब्ध नहीं था' : 'Owner unavailable');
                      } else if (value == 'missed') {
                        await data.markWalkMissed(customer, at);
                      } else if (value == 'reschedule') {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: Text(hi ? 'रविवार के लिए रीशेड्यूल करें?' : 'Reschedule for Sunday?'),
                            content: Text(hi
                                ? 'यह वॉक अगले रविवार को उसी समय के लिए नई Booking बनेगी। पुराना रिकॉर्ड Missed रहेगा।'
                                : 'A new booking will be created for next Sunday at the same time. The original record will remain Missed.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'नहीं' : 'Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hi ? 'रीशेड्यूल' : 'Reschedule')),
                            ],
                          ),
                        );
                        if (confirmed != true || !context.mounted) return;
                        final nextAt = await data.rescheduleMissedWalkToNextSunday(record!);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(hi
                                ? 'रविवार के लिए ${formatDateTime(nextAt)} पर रीशेड्यूल हो गया।'
                                : 'Rescheduled for ${formatDateTime(nextAt)}.'),
                          ));
                        }
                        return;
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(value == 'unavailable'
                              ? (hi ? 'Owner Unavailable स्टेटस सेव हो गया।' : 'Owner Unavailable status saved.')
                              : (hi ? 'Missed स्टेटस सेव हो गया।' : 'Missed status saved.')),
                        ));
                      }
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(hi ? 'स्टेटस सेव नहीं हुआ: $error' : 'Could not save status: $error'),
                        ));
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    if (canReschedule)
                      PopupMenuItem(value: 'reschedule',
                        child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.event_repeat_outlined),
                          title: Text(hi ? 'अगले रविवार रीशेड्यूल करें' : 'Reschedule to Sunday'))),
                    if (canChange) PopupMenuItem(value: 'unavailable',
                      child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_off_outlined),
                        title: Text(hi ? 'Owner Unavailable' : 'Owner Unavailable'))),
                    if (canChange) PopupMenuItem(value: 'missed',
                      child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.event_busy_outlined),
                        title: Text(hi ? 'Missed वॉक' : 'Mark as Missed'))),
                  ],
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const CircleAvatar(
                          radius: 28,
                          backgroundColor: Color(0x1FF47B20),
                          child: Icon(Icons.pets, color: Color(0xFF475569), size: 30),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(petName, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                            Text(customer.name),
                          ],
                        )),
                        Chip(
                          label: Text(status),
                          backgroundColor: statusColor.withOpacity(.12),
                          labelStyle: TextStyle(color: statusColor, fontWeight: FontWeight.w700),
                        ),
                      ]),
                      const Divider(height: 28),
                      _detail(context, hi ? 'तारीख और समय' : 'Date & time', formatDateTime(at)),
                      if (record?.status == 'missed' && record?.finishedAt != null)
                        _detail(context, hi ? 'मिस्ड होने का समय' : 'Marked Missed At', formatDateTime(record!.finishedAt!)),
                      _detail(context, hi ? 'फोन' : 'Phone', customer.phone),
                      _detail(context, hi ? 'पता' : 'Address', customer.address),
                      _detail(context, hi ? 'अवधि' : 'Duration', '${customer.durationMinutes} min'),
                      _detail(context, hi ? 'फीस' : 'Fee', '₹${customer.fee}'),
                      if (record?.unavailableReason.isNotEmpty == true)
                        _detail(context, hi ? 'कारण' : 'Reason', record!.unavailableReason),
                    ],
                  ),
                ),
              ),
              if (walkAlreadyActive && record == null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    hi ? 'पहले चल रही वॉक पूरी करें। उसके बाद नई वॉक शुरू कर पाएँगे।' : 'Finish the active walk before starting a new one.',
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                  ),
                ),
              if (start != null && record == null) ...[
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFF47B20),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: walkAlreadyActive ? null : () {
                      Navigator.pop(context);
                      start!(customer, at);
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(hi ? 'वॉक शुरू करें' : 'Start Walk'),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _detail(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
      Expanded(child: Text(value.isEmpty ? '-' : value)),
    ]),
  );
}
