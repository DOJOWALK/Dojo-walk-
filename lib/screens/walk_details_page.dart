import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';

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
    for (final item in data?.customers ?? const <WalkCustomer>[]) {
      if (item.id == record.customerId) return item;
    }
    return null;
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
      if (item.customerId == c.id &&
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
    final missed = walk.status == 'missed';
    final status = missed ? 'Missed'
      : walk.customerUnavailable ? (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer Unavailable')
      : (hi ? 'पूरी हुई' : 'Completed');
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final time = '${formatClock(started)} – ${finished == null ? '-' : formatClock(finished)}';
    return Scaffold(
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: walk.route.length >= 2
                ? _WalkRouteMap(points: walk.route)
                : Container(
                    color: const Color(0xFFE8E8E8),
                    child: Center(
                      child: Text(hi
                          ? 'मैप दिखाने के लिए पर्याप्त GPS पॉइंट नहीं हैं'
                          : 'Not enough GPS points to show the map'),
                    ),
                  ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 3,
                      child: IconButton(
                        tooltip: hi ? 'वापस' : 'Back',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
                        ),
                        child: Text(
                          hi ? 'वॉक की जानकारी' : 'Walk Details',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (!walk.customerUnavailable && !missed)
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 3,
                        child: IconButton(
                          tooltip: hi ? 'रिपोर्ट शेयर करें' : 'Share report',
                          icon: const Icon(Icons.share_outlined),
                          onPressed: () => _shareReport(context, hi),
                        ),
                      ),
                    if (missed && customerInfo != null)
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 3,
                        child: PopupMenuButton<String>(
                          tooltip: hi ? 'अन्य विकल्प' : 'More options',
                          onSelected: (value) async {
                            if (value != 'reschedule') return;
                            try {
                              final nextAt = await _pickRescheduleDateTime(context, walk.scheduledAt, hi);
                              if (nextAt == null || !context.mounted) return;
                              await data!.rescheduleWalk(
                                customer: customerInfo, sourceAt: walk.scheduledAt, targetAt: nextAt,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text(hi
                                    ? 'मेकअप वॉक ${formatDateTime(nextAt)} पर शेड्यूल हो गई। पुराना Missed रिकॉर्ड सुरक्षित है।'
                                    : 'Make-up walk scheduled for ${formatDateTime(nextAt)}. Original Missed record is preserved.'),
                                ));
                              }
                            } catch (error) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text(hi ? 'रीशेड्यूल नहीं हुआ: $error' : 'Could not reschedule: $error'),
                                ));
                              }
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'reschedule',
                              child: ListTile(contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.event_repeat_outlined),
                                title: Text(hi ? 'रीशेड्यूल करें' : 'Reschedule…'))),
                          ],
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(Icons.more_vert, color: Colors.black87),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.32,
            minChildSize: 0.19,
            maxChildSize: 0.88,
            snap: true,
            snapSizes: const [0.32, 0.62, 0.88],
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 14, offset: Offset(0, -3))],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      const CircleAvatar(
                        backgroundColor: Color(0x1FF47B20),
                        child: Icon(Icons.pets, color: Color(0xFF475569)),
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
                        label: Text(status),
                        backgroundColor: (missed ? Colors.red : walk.customerUnavailable ? Colors.deepOrange : Colors.green).withOpacity(.12),
                        labelStyle: TextStyle(
                          color: missed ? Colors.red : walk.customerUnavailable ? Colors.deepOrange : Colors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ]),
                    const Divider(height: 26),
                    Text(hi ? 'वॉक की जानकारी' : 'Walk information',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _line(hi ? 'स्थिति' : 'Status', status),
                    _line(hi ? 'तारीख' : 'Date', date),
                    _line(hi ? 'समय' : 'Time', time),
                    if (walk.unavailableReason.trim().isNotEmpty)
                      _line(hi ? 'कारण' : 'Reason', walk.unavailableReason),
                    _line(hi ? 'अवधि' : 'Duration', '${walk.durationSeconds ~/ 3600}h ${(walk.durationSeconds ~/ 60) % 60}m'),
                    _line(hi ? 'दूरी' : 'Distance', '${walk.distanceMeters.toStringAsFixed(0)} m'),
                    _line(hi ? 'GPS पॉइंट' : 'GPS points', '${walk.route.length}'),
                    _line(hi ? 'Walk ID' : 'Walk ID', walk.id),
                    if (customerInfo != null) ...[
                      _line(hi ? 'फोन' : 'Phone', customerInfo.phone),
                      _line(hi ? 'पता' : 'Address', customerInfo.address),
                      _line(hi ? 'फीस' : 'Fee', '₹${bookingInfo?.fee ?? customerInfo.fee}'),
                      if (customerInfo.notes.trim().isNotEmpty)
                        _line(hi ? 'निर्देश' : 'Instructions', customerInfo.notes),
                    ],
                    const Divider(height: 26),
                    Text(hi ? 'रिकॉर्ड किया गया रूट' : 'Recorded route',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _line(hi ? 'शुरुआती GPS' : 'Start GPS', walk.route.isEmpty
                        ? '-' : '${walk.route.first['lat']!.toStringAsFixed(5)}, ${walk.route.first['lon']!.toStringAsFixed(5)}'),
                    _line(hi ? 'आखिरी GPS' : 'Finish GPS', walk.route.isEmpty
                        ? '-' : '${walk.route.last['lat']!.toStringAsFixed(5)}, ${walk.route.last['lon']!.toStringAsFixed(5)}'),
                    const Divider(height: 26),
                    Text(hi ? 'वॉक नोट्स' : 'Walk notes',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(walk.notes.isEmpty
                        ? (hi ? 'कोई नोट नहीं जोड़ा गया।' : 'No notes were added.')
                        : walk.notes),
                    const SizedBox(height: 18),
                    if (!walk.customerUnavailable && !missed)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _shareReport(context, hi),
                          icon: const Icon(Icons.share_outlined),
                          label: Text(hi ? 'वॉक रिपोर्ट शेयर करें' : 'Share walk report'),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<DateTime?> _pickRescheduleDateTime(
    BuildContext context, DateTime initial, bool hi,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialDate = initial.isBefore(today) ? today : DateTime(initial.year, initial.month, initial.day);
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: DateTime(now.year + 5),
      helpText: hi ? 'नई वॉक की तारीख चुनें' : 'Choose make-up walk date',
      cancelText: hi ? 'रद्द करें' : 'Cancel',
      confirmText: hi ? 'आगे' : 'Next',
    );
    if (date == null || !context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: hi ? 'नई वॉक का समय चुनें' : 'Choose make-up walk time',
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
        final active = store.activeWalk;
        final alreadyActive = active != null;
        final activeForThisWalk = active != null &&
            active.customerId == c.id &&
            active.scheduledAt.year == when.year &&
            active.scheduledAt.month == when.month &&
            active.scheduledAt.day == when.day &&
            active.scheduledAt.hour == when.hour &&
            active.scheduledAt.minute == when.minute;
        final now = DateTime.now();
        final windowExpired = isWalkStartWindowExpired(when, now);
        final late = record == null && isWalkLate(when, now) && !windowExpired;
        final missed = record?.status == 'missed' ||
            (record == null && windowExpired && !activeForThisWalk);
        final canStart = record == null && !alreadyActive && canStartWalkAt(when, now);
        final unavailable = record?.customerUnavailable == true || record?.status == 'owner_unavailable';
        final status = missed ? (hi ? 'मिस्ड' : 'Missed')
          : unavailable ? (hi ? 'ओनर उपलब्ध नहीं' : 'Owner Unavailable')
          : record != null ? (hi ? 'पूरी हुई' : 'Completed')
          : alreadyActive ? (hi ? 'वॉक जारी है' : 'In Progress')
          : late ? (hi ? 'लेट' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled');
        final statusColor = missed || late ? Colors.deepOrange
          : unavailable ? Colors.blueGrey : record != null ? Colors.green : const Color(0xFFF47B20);
        final canChange = record == null && !alreadyActive;
        final canReschedule = missed || (record == null && !alreadyActive);
        return Scaffold(
          appBar: AppBar(
            title: Text(hi ? 'वॉक की जानकारी' : 'Walk Details'),
            actions: [
              if (canChange || canReschedule)
                PopupMenuButton<String>(
                  tooltip: hi ? 'वॉक स्टेटस बदलें' : 'Change walk status',
                  onSelected: (value) async {
                    try {
                      if (value == 'unavailable') {
                        await store.markCustomerUnavailable(c, when,
                          hi ? 'मालिक उपलब्ध नहीं था' : 'Owner unavailable');
                      } else if (value == 'missed') {
                        await store.markWalkMissed(c, when);
                      } else if (value == 'reschedule') {
                        final nextAt = await _pickRescheduleDateTime(context, when, hi);
                        if (nextAt == null || !context.mounted) return;
                        await store.rescheduleWalk(customer: c, sourceAt: when, targetAt: nextAt);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(hi
                              ? 'मेकअप वॉक ${formatDateTime(nextAt)} पर शेड्यूल हो गई। पुराना रिकॉर्ड सुरक्षित है।'
                              : 'Make-up walk scheduled for ${formatDateTime(nextAt)}. Original record is preserved.'),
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
                          title: Text(hi ? 'तारीख और समय बदलें' : 'Reschedule…'))),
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
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const CircleAvatar(radius: 28, backgroundColor: Color(0x1FF47B20),
                        child: Icon(Icons.pets, color: Color(0xFF475569), size: 30)),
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
                    _line(hi ? 'तारीख और समय' : 'Date & time', formatDateTime(when)),
                    _line(hi ? 'फोन' : 'Phone', c.phone),
                    _line(hi ? 'पता' : 'Address', c.address),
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
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF47B20),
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
                      : now.isBefore(when)
                        ? (hi ? 'निर्धारित समय पर उपलब्ध होगा' : 'Available at scheduled time')
                        : (hi ? 'शुरू करने की समय-सीमा खत्म' : 'Start window ended')),
                  ),
                ),
              ],
              if (record != null && !record.customerUnavailable && record.status != 'missed')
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
          Polyline(points: locations, color: const Color(0xFF475569), strokeWidth: 5),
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
