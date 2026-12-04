import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';
import '../data/app_repository.dart';
import '../data/walk_status_engine.dart';
import '../utils/time_format.dart';
import '../utils/booking_walk_design.dart';
import '../utils/business_time.dart';

class WalkDetailsPage extends StatelessWidget {
  const WalkDetailsPage({super.key, required WalkRecord walk, this.data})
      : walk = walk, customer = null, at = null, start = null;

  const WalkDetailsPage.scheduled({
    super.key,
    required this.customer,
    required this.at,
    required this.data,
    this.start,
  }) : walk = null;

  final WalkRecord? walk;
  final WalkCustomer? customer;
  final DateTime? at;
  final AppData? data;
  final void Function(WalkCustomer, DateTime)? start;

  WalkCustomer? _customerForWalk(WalkRecord record) {
    WalkCustomer? base;
    for (final item in data?.customers ?? const <WalkCustomer>[]) {
      if (item.id == record.customerId) { base = item; break; }
    }
    if (base == null) return null;
    final booking = _bookingForWalk(record);
    final pet = base.customerPets.firstWhere(
      (item) => item.id == (booking?.petId ?? ''),
      orElse: () => base!.customerPets.first,
    );
    return WalkCustomer(
      id: base.id, name: base.name, phone: base.phone, address: base.address,
      addressFlat: base.addressFlat, addressSociety: base.addressSociety,
      addressArea: base.addressArea, addressCity: base.addressCity, addressPin: base.addressPin,
      pets: [pet],
      petName: booking?.petName.isNotEmpty == true
          ? booking!.petName
          : record.petName.isNotEmpty ? record.petName : pet.name,
      breed: pet.breed, age: pet.age, notes: pet.notes,
      fee: booking?.fee ?? base.fee, days: booking?.days ?? base.days,
      time: booking?.time ?? base.time, eveningTime: booking?.eveningTime ?? base.eveningTime,
      walkSession: booking?.walkSession ?? base.walkSession,
      billingPlan: booking?.billingPlan ?? base.billingPlan,
      sundaySession: booking?.sundaySession ?? base.sundaySession,
      customTimes: booking?.customTimes ?? base.customTimes,
      bookingId: record.bookingId,
      durationMinutes: booking?.durationMinutes ?? base.durationMinutes,
      active: base.active,
    );
  }

  WalkBooking? _bookingForWalk(WalkRecord record) {
    for (final item in data?.bookings ?? const <WalkBooking>[]) {
      if (item.id == record.bookingId) return item;
    }
    return null;
  }

  WalkRecord? _scheduledRecord() {
    final c = customer!;
    final when = at!;
    for (final item in data!.walks) {
      if (item.customerId == c.id && (item.bookingId == c.bookingId || (item.bookingId.isEmpty && c.bookingId.startsWith('legacy-'))) &&
          item.scheduledAt.year == when.year &&
          item.scheduledAt.month == when.month &&
          item.scheduledAt.day == when.day &&
          item.scheduledAt.hour == when.hour &&
          item.scheduledAt.minute == when.minute) return item;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (customer != null) return _buildScheduled(context);
    final walk = this.walk!;
    final customerInfo = _customerForWalk(walk);
    final bookingInfo = _bookingForWalk(walk);
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final missed = walk.status == WalkStatusEngine.missedStatus;
    final rescheduled = walk.status == WalkStatusEngine.rescheduledStatus;
    final status = missed ? 'Missed'
      : rescheduled ? (hi ? 'Make-up से कवर' : 'Covered by Make-up')
      : walk.customerUnavailable ? (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer Unavailable')
      : (hi ? 'पूरी हुई' : 'Completed');
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final time = '${formatClock(started)} – ${finished == null ? '-' : formatClock(finished)}';
    return Scaffold(
      appBar: AppBar(
        title: Text(missed ? 'Missed Walk' : rescheduled ? (hi ? 'कवर की गई वॉक' : 'Covered Walk') : 'Completed Walk'),
        actions: [
          if (!missed && !rescheduled && !walk.customerUnavailable)
            IconButton(
              tooltip: hi ? 'रिपोर्ट शेयर करें' : 'Share report',
              icon: const Icon(Icons.share_outlined),
              onPressed: () => _shareReport(context, hi),
            ),
          if (missed && customerInfo != null)
            PopupMenuButton<String>(
              tooltip: hi ? 'अन्य विकल्प' : 'More options',
              onSelected: (value) async {
                if (value != 'reschedule') return;
                try {
                  final nextAt = await _pickRescheduleDateTime(context, walk.scheduledAt, hi);
                  if (nextAt == null || !context.mounted) return;
                  await AppRepository.instance.rescheduleWalk(data!, 
                    customer: customerInfo, sourceAt: walk.scheduledAt, targetAt: nextAt,
                  );
                  if (context.mounted) {
                    await showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        icon: const Icon(Icons.check_circle, color: Colors.green, size: 36),
                        title: Text(hi ? 'वॉक शेड्यूल हो गई' : 'Walk scheduled successfully'),
                        content: Text(hi
                          ? 'नई Make-up Walk: ${formatDateTime(nextAt)}। पुराना Missed रिकॉर्ड सुरक्षित है।'
                          : 'New make-up walk: ${formatDateTime(nextAt)}. Original Missed record is preserved.'),
                        actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext),
                          child: Text(hi ? 'ठीक है' : 'OK'))],
                      ),
                    );
                  }
                } catch (error) {
                  if (context.mounted) {
                    await showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        icon: const Icon(Icons.error_outline, color: Colors.red, size: 36),
                        title: Text(hi ? 'वॉक शेड्यूल नहीं हुई' : 'Walk was not scheduled'),
                        content: Text(error.toString()),
                        actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext),
                          child: Text(hi ? 'समझ गया' : 'OK'))],
                      ),
                    );
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'reschedule',
                  child: ListTile(contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_repeat_outlined),
                    title: Text(hi ? 'Make-up Walk शेड्यूल करें' : 'Schedule Make-up Walk…'))),
              ],
            ),
        ],
      ),
      body: (missed || rescheduled || walk.customerUnavailable)
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                WalkProgressFlow(
                  stage: 0,
                  hi: hi,
                  exceptionStatus: missed ? WalkStatusEngine.missedStatus : rescheduled ? WalkStatusEngine.rescheduledStatus : 'unavailable',
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const CircleAvatar(
                            radius: 28,
                            backgroundColor: Color(0x1FF47B20),
                            child: Icon(Icons.pets, color: BookingWalkDesign.secondary, size: 30),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(walk.petName, style: Theme.of(context).textTheme.titleLarge),
                              Text(walk.customerName, style: const TextStyle(color: Colors.grey)),
                            ],
                          )),
                          Chip(
                            label: Text(rescheduled ? (hi ? 'Make-up से कवर' : 'Covered by Make-up') : walk.customerUnavailable ? (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer Unavailable') : (hi ? 'मिस्ड' : 'Missed')),
                            backgroundColor: rescheduled || walk.customerUnavailable ? const Color(0x1FF47B20) : const Color(0x1FF44336),
                            labelStyle: TextStyle(color: rescheduled || walk.customerUnavailable ? BookingWalkDesign.primary : Colors.red, fontWeight: FontWeight.w700),
                          ),
                        ]),
                        const Divider(height: 28),
                        Text(hi ? 'निर्धारित वॉक' : 'Scheduled walk',
                          style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        _line(hi ? 'Walk ID' : 'Walk ID', walk.id),
                        _line(hi ? 'Booking ID' : 'Booking ID', walk.bookingId.isEmpty ? '-' : walk.bookingId),
                        _line(hi ? 'Customer ID' : 'Customer ID', walk.customerId),
                        if (bookingInfo?.petId.isNotEmpty == true) _line(hi ? 'Pet ID' : 'Pet ID', bookingInfo!.petId),
                        _line(hi ? 'तारीख' : 'Date', formatDateTime(walk.scheduledAt)),
                        _line(hi ? 'स्थिति' : 'Status', rescheduled ? (hi ? 'Make-up से कवर' : 'Covered by Make-up') : (hi ? 'मिस्ड' : 'Missed')),
                        if (rescheduled && walk.rescheduledFor != null) ...[
                          _line(hi ? 'Make-up दिन' : 'Make-up day', (hi ? ['सोमवार','मंगलवार','बुधवार','गुरुवार','शुक्रवार','शनिवार','रविवार'] : ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'])[walk.rescheduledFor!.weekday - 1]),
                          _line(hi ? 'Make-up तारीख' : 'Make-up date', formatDateTime(walk.rescheduledFor!)),
                          _line(hi ? 'Make-up समय' : 'Make-up time', formatClock(walk.rescheduledFor!)),
                        ],
                        if (customerInfo != null) ...[
                          _line(hi ? 'फोन' : 'Phone', customerInfo.phone),
                          _line(hi ? 'पता' : 'Address', customerInfo.address),
                          _line(hi ? 'अवधि' : 'Planned duration', '${customerInfo.durationMinutes} min'),
                          _line(hi ? 'फीस' : 'Fee', '₹${bookingInfo?.fee ?? customerInfo.fee}'),
                          if (customerInfo.notes.trim().isNotEmpty)
                            _line(hi ? 'निर्देश' : 'Instructions', customerInfo.notes),
                        ],
                        if (walk.unavailableReason.trim().isNotEmpty)
                          _line(hi ? 'कारण' : 'Reason', walk.unavailableReason),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.info_outline),
                      const SizedBox(width: 10),
                      Expanded(child: Text(hi
                        ? (rescheduled ? 'यह वॉक एक बार की Make-up Walk से कवर हो गई है। नई वॉक आपकी चुनी हुई तारीख और समय पर Upcoming में मिलेगी।' : walk.customerUnavailable ? 'इस निर्धारित वॉक के समय ग्राहक उपलब्ध नहीं था। कारण ऊपर दिया गया है।' : 'इस वॉक का GPS रूट रिकॉर्ड नहीं हुआ, इसलिए यहाँ मैप उपलब्ध नहीं है। ऊपर ⋮ से नई तारीख और समय चुनकर इसे रीशेड्यूल कर सकते हैं।')
                        : (rescheduled ? 'This original walk is covered by a one-time Make-up Walk. It appears in Upcoming at the date and time you selected.' : walk.customerUnavailable ? 'The customer was unavailable for this scheduled walk. The reason is shown above.' : 'No GPS route was recorded for this missed walk, so there is no map to show. Use ⋮ above to choose a new date and time.'))),
                    ]),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                Expanded(
                  flex: 6,
                  child: walk.route.length >= 2
                    ? _WalkRouteMap(points: walk.route)
                    : Container(
                        width: double.infinity,
                        color: const Color(0xFFE8E8E8),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(hi
                              ? 'इस वॉक के लिए पर्याप्त GPS पॉइंट रिकॉर्ड नहीं हुए।'
                              : 'Not enough GPS points were recorded for this walk.'),
                          ),
                        ),
                      ),
                ),
                Expanded(
                  flex: 5,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                    children: [
                      WalkProgressFlow(stage: 2, hi: hi),
                      const SizedBox(height: 12),
                      Row(children: [
                        const CircleAvatar(
                          backgroundColor: Color(0x1FF47B20),
                          child: Icon(Icons.pets, color: BookingWalkDesign.secondary),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(walk.petName, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            Text(walk.customerName, style: const TextStyle(color: Colors.grey)),
                          ],
                        )),
                        Chip(
                          label: Text(status),
                          backgroundColor: Colors.green.withOpacity(.12),
                          labelStyle: const TextStyle(color: Colors.green, fontWeight: FontWeight.w700),
                        ),
                      ]),
                      const Divider(height: 22),
                      _line('Walk ID', walk.id),
                      _line('Booking ID', walk.bookingId.isEmpty ? '-' : walk.bookingId),
                      _line('Customer ID', walk.customerId),
                      if (bookingInfo?.petId.isNotEmpty == true) _line('Pet ID', bookingInfo!.petId),
                      _line(hi ? 'तारीख' : 'Date', date),
                      _line(hi ? 'समय' : 'Time', time),
                      _line(hi ? 'अवधि' : 'Duration', '${walk.durationSeconds ~/ 3600}h ${(walk.durationSeconds ~/ 60) % 60}m'),
                      _line(hi ? 'दूरी' : 'Distance', walk.distanceMeters >= 1000
                        ? '${(walk.distanceMeters / 1000).toStringAsFixed(2)} km'
                        : '${walk.distanceMeters.toStringAsFixed(0)} m'),
                      _line(hi ? 'GPS पॉइंट' : 'GPS points', '${walk.route.length}'),
                      _line(hi ? 'Pee' : 'Pee', '${walk.peeCount}'),
                      _line(hi ? 'Poop' : 'Poop', '${walk.poopCount}'),
                      if (customerInfo != null) ...[
                        _line(hi ? 'फोन' : 'Phone', customerInfo.phone),
                        _line(hi ? 'पता' : 'Address', customerInfo.address),
                      ],
                      if (walk.notes.trim().isNotEmpty) ...[
                        const Divider(height: 18),
                        Text(hi ? 'वॉक नोट्स' : 'Walk notes',
                          style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 5),
                        Text(walk.notes),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Future<DateTime?> _pickRescheduleDateTime(
    BuildContext context, DateTime initial, bool hi,
  ) async {
    final now = BusinessTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialDate = initial.isBefore(today) ? today : DateTime(initial.year, initial.month, initial.day);
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: DateTime(now.year + 5),
      helpText: hi ? 'Make-up Walk की तारीख चुनें' : 'Choose Make-up Walk date',
      cancelText: hi ? 'रद्द करें' : 'Cancel',
      confirmText: hi ? 'आगे' : 'Next',
    );
    if (date == null || !context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: hi ? 'Make-up Walk का समय चुनें' : 'Choose Make-up Walk time',
      cancelText: hi ? 'रद्द करें' : 'Cancel',
      confirmText: hi ? 'सेव करें' : 'Save',
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Widget _buildScheduled(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = customer!;
    final when = at!;
    final store = data!;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final record = _scheduledRecord();
        Map<String, dynamic>? timeOverride;
        for (final item in c.scheduleOverrides) {
          final replacement = BusinessTime.tryParse(item['newAt'] as String?);
          if (replacement != null && replacement.year == when.year &&
              replacement.month == when.month && replacement.day == when.day &&
              replacement.hour == when.hour && replacement.minute == when.minute) {
            timeOverride = item;
            break;
          }
        }
        final active = store.activeWalk;
        final alreadyActive = active != null;
        final activeForThisWalk = active != null &&
            active.customerId == c.id && (active.bookingId == c.bookingId || (active.bookingId.isEmpty && c.bookingId.startsWith('legacy-'))) &&
            active.scheduledAt.year == when.year &&
            active.scheduledAt.month == when.month &&
            active.scheduledAt.day == when.day &&
            active.scheduledAt.hour == when.hour &&
            active.scheduledAt.minute == when.minute;
        final now = BusinessTime.now();
        final windowExpired = isWalkStartWindowExpired(when, now);
        final late = record == null && isWalkLate(when, now) && !windowExpired;
        final missed = WalkStatusEngine.isMissed(record?.status ?? '') ||
            (record == null && windowExpired && !activeForThisWalk);
        final canStart = record == null && !alreadyActive && canStartWalkAt(when, now);
        final unavailable = record != null && WalkStatusEngine.isUnavailable(record.customerUnavailable, record.status);
        final status = missed ? (hi ? 'मिस्ड' : 'Missed')
          : unavailable ? (hi ? 'ओनर उपलब्ध नहीं' : 'Owner Unavailable')
          : record != null ? (hi ? 'पूरी हुई' : 'Completed')
          : activeForThisWalk ? (hi ? 'वॉक जारी है' : 'In Progress')
          : late ? (hi ? 'लेट' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled');
        final statusColor = missed || late ? Colors.deepOrange
          : unavailable ? Colors.blueGrey : record != null ? Colors.green : BookingWalkDesign.primary;
        final canChange = record == null && !alreadyActive && !windowExpired;
        final canReschedule = missed || late || unavailable;
        return Scaffold(
          appBar: AppBar(
            title: Text(hi ? 'वॉक की जानकारी' : 'Walk Details'),
            actions: [
              if (canChange || canReschedule)
                PopupMenuButton<String>(
                  tooltip: hi ? 'वॉक स्टेटस बदलें' : 'Change walk status',
                  onSelected: (value) async {
                    try {
                      if (value == 'time') {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.fromDateTime(when),
                          helpText: hi ? 'इस तारीख की नई वॉक टाइम' : 'New time for this date only',
                          cancelText: hi ? 'रद्द करें' : 'Cancel',
                          confirmText: hi ? 'आगे' : 'Next',
                        );
                        if (picked == null || !context.mounted) return;
                        final nextAt = BusinessTime.at(when.year, when.month, when.day, picked.hour, picked.minute);
                        final reasonController = TextEditingController();
                        final reason = await showDialog<String>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: Text(hi ? 'समय बदलने का कारण' : 'Reason for time change'),
                            content: TextField(
                              controller: reasonController,
                              autofocus: true,
                              maxLines: 2,
                              decoration: InputDecoration(
                                hintText: hi ? 'जैसे ग्राहक ने 1 घंटा बाद कहा' : 'e.g. Customer requested one hour later',
                              ),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(dialogContext),
                                child: Text(hi ? 'रद्द करें' : 'Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(dialogContext, reasonController.text.trim()),
                                child: Text(hi ? 'सेव करें' : 'Save')),
                            ],
                          ),
                        );
                        reasonController.dispose();
                        if (reason == null || !context.mounted) return;
                        await AppRepository.instance.changeScheduledWalkTime(
                          store, customer: c, scheduledAt: when, newAt: nextAt, reason: reason,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(hi
                              ? 'सिर्फ इस तारीख की वॉक का समय बदल गया। बाकी दिनों का समय वही रहेगा।'
                              : 'Only this date’s walk time changed. The recurring booking remains unchanged.'),
                          ));
                          Navigator.of(context).pop();
                        }
                        return;
                      } else if (value == 'unavailable') {
                        await AppRepository.instance.markCustomerUnavailable(store, c, when,
                          hi ? 'मालिक उपलब्ध नहीं था' : 'Owner unavailable');
                      } else if (value == WalkStatusEngine.missedStatus) {
                        await AppRepository.instance.markWalkMissed(store, c, when);
                      } else if (value == 'reschedule') {
                        final nextAt = await _pickRescheduleDateTime(context, when, hi);
                        if (nextAt == null || !context.mounted) return;
                        await AppRepository.instance.rescheduleWalk(store, customer: c, sourceAt: when, targetAt: nextAt);
                        if (context.mounted) {
                          await showDialog<void>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            icon: const Icon(Icons.check_circle, color: Colors.green, size: 36),
                            title: Text(hi ? 'वॉक शेड्यूल हो गई' : 'Walk scheduled successfully'),
                            content: Text(hi
                              ? 'नई Make-up Walk: ${formatDateTime(nextAt)}। पुराना रिकॉर्ड सुरक्षित है।'
                              : 'New make-up walk: ${formatDateTime(nextAt)}. Original record is preserved.'),
                            actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext),
                              child: Text(hi ? 'ठीक है' : 'OK'))],
                          ),
                        );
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
                    if (canChange)
                      PopupMenuItem(value: 'time',
                        child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.schedule_outlined),
                          title: Text(hi ? 'सिर्फ आज का Walk Time बदलें' : 'Change this walk time only'))),
                    if (canReschedule)
                      PopupMenuItem(value: 'reschedule',
                        child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.event_repeat_outlined),
                          title: Text(hi ? 'Make-up Walk शेड्यूल करें' : 'Schedule Make-up Walk…'))),
                    if (canChange) PopupMenuItem(value: 'unavailable',
                      child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_off_outlined),
                        title: Text(hi ? 'Owner Unavailable' : 'Owner Unavailable'))),
                  ],
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              WalkProgressFlow(
                stage: record != null ? 2 : activeForThisWalk ? 1 : 0,
                hi: hi,
                exceptionStatus: missed ? WalkStatusEngine.missedStatus : unavailable ? 'unavailable' : null,
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const CircleAvatar(radius: 28, backgroundColor: Color(0x1FF47B20),
                        child: Icon(Icons.pets, color: BookingWalkDesign.secondary, size: 30)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.petName.isEmpty ? c.name : c.petName,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                        Text(c.name),
                      ])),
                      Chip(label: Text(status),
                        backgroundColor: statusColor.withOpacity(.12),
                        labelStyle: TextStyle(color: statusColor, fontWeight: FontWeight.w700)),
                    ]),
                    const Divider(height: 28),
                    _line('Booking ID', c.bookingId.isEmpty ? '-' : c.bookingId),
                    _line('Customer ID', c.id),
                    if (c.pets.isNotEmpty) _line('Pet ID', c.pets.first.id),
                    if (_scheduledRecord() != null) _line('Walk ID', _scheduledRecord()!.id),
                    _line(hi ? 'तारीख और समय' : 'Date & time', formatDateTime(when)),
                    if (timeOverride != null) ...[
                      _line(hi ? 'मूल समय' : 'Original time',
                        formatDateTime(BusinessTime.parse(timeOverride!['originalAt'] as String))),
                      _line(hi ? 'मूल Session' : 'Original session',
                        (timeOverride!['originalSession'] ?? '').toString()),
                      _line(hi ? 'नया Session' : 'New session',
                        (timeOverride!['newSession'] ?? '').toString()),
                      if ((timeOverride!['reason'] ?? '').toString().trim().isNotEmpty)
                        _line(hi ? 'समय बदलने का कारण' : 'Change reason',
                          (timeOverride!['reason'] ?? '').toString()),
                    ],
                    _line(hi ? 'फोन' : 'Phone', c.phone),
                    _line(hi ? 'कहाँ जाना है' : 'Walk location', c.address.isEmpty ? (hi ? 'पता उपलब्ध नहीं' : 'Address not available') : c.address),
                    _line(hi ? 'अवधि' : 'Duration', '${c.durationMinutes} min'),
                    _line(hi ? 'फीस' : 'Fee', '₹${c.fee}'),
                    if (c.notes.trim().isNotEmpty)
                      _line(hi ? 'निर्देश' : 'Instructions', c.notes),
                    if (record?.unavailableReason.isNotEmpty == true)
                      _line(hi ? 'कारण' : 'Reason', record!.unavailableReason),
                  ]),
                ),
              ),
              if (alreadyActive && record == null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    hi ? 'पहले चल रही वॉक पूरी करें। उसके बाद नई वॉक शुरू कर पाएँगे।'
                      : 'Finish the active walk before starting a new one.',
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                  ),
                ),
              if (record == null && start != null) ...[
                const SizedBox(height: 18),
                SizedBox(width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: BookingWalkDesign.primary,
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: canStart ? () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: Text(hi ? 'वॉक शुरू करें?' : 'Start this walk?'),
                          content: Text(hi
                              ? '${c.petName.isEmpty ? c.name : c.petName} की वॉक अभी शुरू करें?'
                              : 'Are you ready to start the walk for ${c.petName.isEmpty ? c.name : c.petName}?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialogContext, false),
                              child: Text(hi ? 'रद्द करें' : 'Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(dialogContext, true),
                              child: Text(hi ? 'हाँ, शुरू करें' : 'Yes, start walk'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true || !context.mounted) return;
                      Navigator.pop(context);
                      start!(c, when);
                    } : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(canStart
                      ? (hi ? 'वॉक शुरू करें' : 'Start Walk')
                      : now.isBefore(walkStartAvailableAt(when))
                        ? (hi ? formatClock(walkStartAvailableAt(when)) + ' से उपलब्ध होगा' : 'Available from ' + formatClock(walkStartAvailableAt(when)))
                        : (hi ? 'शुरू करने की समय-सीमा खत्म' : 'Start window ended')),
                  ),
                ),
              ],
              if (record != null && !record.customerUnavailable && record.status != WalkStatusEngine.missedStatus)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => WalkDetailsPage(walk: record, data: store))),
                    icon: const Icon(Icons.map_outlined),
                    label: Text(hi ? 'सेव की गई वॉक रिपोर्ट देखें' : 'View saved walk report'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _shareReport(BuildContext context, bool hi) async {
    final walk = this.walk!;
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final distance = walk.distanceMeters >= 1000 ? '${(walk.distanceMeters / 1000).toStringAsFixed(2)} km' : '${walk.distanceMeters.toStringAsFixed(0)} m';
    final report = hi
      ? '🐾 *DOJO WALK – वॉक रिपोर्ट*\n\n🐶 *${walk.petName} की वॉक पूरी हुई!*\n\nनमस्ते ${walk.customerName}! 😊\n\n📅 तारीख: $date\n🕖 समय: ${formatClock(started)} – ${finished == null ? '-' : formatClock(finished)}\n⏱️ अवधि: ${walk.durationSeconds ~/ 60} मिनट\n📍 दूरी: $distance\n\n🐾 Pee: ${walk.peeCount}\n💩 Poop: ${walk.poopCount}\n\nआपके पेट की खुशहाली हमारे लिए सबसे ज़रूरी है। ❤️\n*DOJO WALK*'
      : '🐾 *DOJO WALK – Walk Report*\n\n🐶 *${walk.petName}’s walk is completed!*\n\nHello ${walk.customerName}! 😊\n\n📅 Date: $date\n🕖 Time: ${formatClock(started)} – ${finished == null ? '-' : formatClock(finished)}\n⏱️ Duration: ${walk.durationSeconds ~/ 60} min\n📍 Distance: $distance\n\n🐾 Pee: ${walk.peeCount}\n💩 Poop: ${walk.poopCount}\n\nThank you for choosing *DOJO WALK*. Your pet’s happiness is our priority! ❤️';
    await Share.share(report, subject: hi ? 'DOJO WALK वॉक रिपोर्ट' : 'DOJO WALK Walk Report');
  }

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Expanded(child: Text(label, style: const TextStyle(color: Colors.grey))),
      Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );
}

class _WalkRouteMap extends StatelessWidget {
  const _WalkRouteMap({required this.points});
  final List<Map<String, dynamic>> points;

  @override
  Widget build(BuildContext context) {
    final locations = points
        .map((p) => LatLng(p['lat']!, p['lon']!))
        .toList(growable: false);
    final center = LatLng(
      locations.map((p) => p.latitude).reduce((a, b) => a + b) / locations.length,
      locations.map((p) => p.longitude).reduce((a, b) => a + b) / locations.length,
    );
    final bounds = LatLngBounds.fromPoints(locations);
    final hasRouteExtent = locations.any((point) =>
        (point.latitude - locations.first.latitude).abs() > 0.00001 ||
        (point.longitude - locations.first.longitude).abs() > 0.00001);
    return FlutterMap(
      options: hasRouteExtent
          ? MapOptions(
              initialCenter: center,
              initialZoom: 16,
              initialCameraFit: CameraFit.bounds(
                bounds: bounds,
                padding: const EdgeInsets.all(36),
              ),
            )
          : MapOptions(initialCenter: center, initialZoom: 16),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.dojowalk.walk_manager_pro',
        ),
        PolylineLayer(polylines: [
          Polyline(points: locations, color: BookingWalkDesign.secondary, strokeWidth: 5),
        ]),
        MarkerLayer(markers: [
          Marker(
            point: locations.first,
            width: 42,
            height: 42,
            child: const Icon(Icons.trip_origin, color: Colors.green, size: 30),
          ),
          Marker(
            point: locations.last,
            width: 42,
            height: 42,
            child: const Icon(Icons.location_on, color: Colors.red, size: 36),
          ),
        ]),
        const RichAttributionWidget(
          attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
        ),
      ],
    );
  }
}
