import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../data/app_data.dart';
import '../data/app_repository.dart';
import '../data/customer_booking_engine.dart';
import '../data/booking_lifecycle_engine.dart';
import '../data/finance_data.dart';
import '../utils/time_format.dart';
import '../services/walk_gps_tracker.dart';
import '../services/auth_service.dart';
import '../utils/booking_walk_design.dart';
import '../utils/numeric_ids.dart';

import 'customer_profile_page.dart';
import 'walk_details_page.dart';const appOrange = BookingWalkDesign.primary;
import '../utils/business_time.dart';

/// Encodes a full 10-digit Open Location Code (Plus Code).
String _fullPlusCode(double latitude, double longitude) {
  const alphabet = '23456789CFGHJMPQRVWX';
  const resolutions = [20.0, 1.0, 0.05, 0.0025, 0.000125];
  var lat = (latitude + 90.0).clamp(0.0, 180.0 - 1e-10).toDouble();
  var lon = ((longitude + 180.0) % 360.0);
  if (lon < 0) lon += 360.0;
  final code = StringBuffer();
  for (final resolution in resolutions) {
    final latDigit = (lat / resolution).floor().clamp(0, 19);
    final lonDigit = (lon / resolution).floor().clamp(0, 19);
    code
      ..write(alphabet[latDigit])
      ..write(alphabet[lonDigit]);
    lat -= latDigit * resolution;
    lon -= lonDigit * resolution;
  }
  final digits = code.toString();
  return digits.substring(0, 8) + '+' + digits.substring(8);
}

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key, required this.data, this.showAppBar = false, this.initialFilter = 'all'});
  final AppData data;
  final bool showAppBar;
  final String initialFilter;

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  final TextEditingController _search = TextEditingController();
  late String _statusFilter = widget.initialFilter;

  static const Color _primary = appOrange;
  static const Color _secondary = BookingWalkDesign.secondary;
  static const Color _page = BookingWalkDesign.page;
  static const Color _softPrimary = BookingWalkDesign.softPrimary;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final query = _search.text.trim().toLowerCase();
    final activeCount = AppRepository.instance.activeCustomers(widget.data).length;
    final inactiveCount = widget.data.customers.length - activeCount;
    final customers = AppRepository.instance.customersMatchingQuery(
      widget.data,
      active: _statusFilter == 'active' ? true
        : _statusFilter == 'inactive' ? false : null,
      query: query,
    );

    return Scaffold(
      backgroundColor: _page,
      appBar: widget.showAppBar ? AppBar(
        title: Text(hi ? 'ग्राहक' : 'Customers'),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ) : null,
      body: Column(children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
            children: [
              Row(children: [
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hi ? 'आपके ग्राहक' : 'Your customers',
                      style: const TextStyle(color: _secondary, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(hi ? 'ग्राहक और उनके डॉग एक जगह मैनेज करें' : 'Manage your customers and their dogs in one place',
                      style: TextStyle(color: _secondary.withOpacity(.72), fontSize: 12.5)),
                  ],
                )),
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(color: _softPrimary, borderRadius: BorderRadius.circular(15)),
                  child: const Icon(Icons.people_alt_rounded, color: _primary, size: 25),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _customerSummary(
                  label: hi ? 'Active' : 'Active',
                  count: activeCount,
                  icon: Icons.check_circle_rounded,
                  color: _primary,
                )),
                const SizedBox(width: 10),
                Expanded(child: _customerSummary(
                  label: hi ? 'Deactive' : 'Inactive',
                  count: inactiveCount,
                  icon: Icons.pause_circle_filled_rounded,
                  color: _secondary,
                )),
              ]),
              const SizedBox(height: 16),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded, color: _primary),
                  hintText: hi ? 'डॉग, ग्राहक या मोबाइल नंबर खोजें' : 'Search dog, customer or mobile number',
                  hintStyle: TextStyle(color: _secondary.withOpacity(.55), fontSize: 13),
                  suffixIcon: _search.text.isEmpty ? null : IconButton(
                    icon: const Icon(Icons.close_rounded, color: _secondary),
                    tooltip: hi ? 'खोज हटाएँ' : 'Clear search',
                    onPressed: () { _search.clear(); setState(() {}); },
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: BookingWalkDesign.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: BookingWalkDesign.border)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: _primary, width: 1.5)),
                ),
              ),
              const SizedBox(height: 13),
              Row(children: [
                Expanded(child: _customerFilter('all', hi ? 'सभी' : 'All', widget.data.customers.length)),
                const SizedBox(width: 7),
                Expanded(child: _customerFilter('active', 'Active', activeCount)),
                const SizedBox(width: 7),
                Expanded(child: _customerFilter('inactive', 'Inactive', inactiveCount)),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Text(_statusFilter == 'active'
                    ? (hi ? 'Active ग्राहक' : 'Active customers')
                    : _statusFilter == 'inactive'
                        ? (hi ? 'Inactive ग्राहक' : 'Inactive customers')
                        : (hi ? 'सभी ग्राहक' : 'All customers'),
                  style: const TextStyle(color: _secondary, fontWeight: FontWeight.w800, fontSize: 15)),
                const Spacer(),
                Text('${customers.length} ${hi ? 'कुल' : 'total'}',
                  style: TextStyle(color: _secondary.withOpacity(.7), fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 9),
              if (widget.data.customers.isEmpty)
                _customerEmpty(hi ? 'अभी कोई ग्राहक नहीं है' : 'No customers yet',
                  hi ? 'नया ग्राहक जोड़ने पर यहाँ दिखाई देगा।' : 'New customers will appear here.')
              else if (customers.isEmpty)
                _customerEmpty(
                  query.isNotEmpty
                    ? (hi ? 'कोई ग्राहक नहीं मिला' : 'No matching customers found')
                    : (_statusFilter == 'active'
                        ? (hi ? 'कोई Active ग्राहक नहीं है' : 'No active customers')
                        : _statusFilter == 'inactive'
                            ? (hi ? 'कोई Inactive ग्राहक नहीं है' : 'No inactive customers')
                            : (hi ? 'कोई ग्राहक नहीं है' : 'No customers found')),
                  hi ? 'दूसरा फ़िल्टर चुनें या खोज बदलें।' : 'Try another filter or change your search.',
                )
              else
                ...customers.map((c) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => CustomerProfilePage(
                          data: widget.data,
                          customer: c,
                          onAddBooking: () => Navigator.push(context, MaterialPageRoute(
                            builder: (_) => RejoiningBookingPage(data: widget.data, customer: c),
                          )),
                        ),
                      )),
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE9EBEF)),
                        ),
                        child: Row(children: [
                          Stack(alignment: Alignment.bottomRight, children: [
                            Container(
                              width: 48, height: 48,
                              decoration: BoxDecoration(color: _softPrimary, borderRadius: BorderRadius.circular(15)),
                              child: const Icon(Icons.pets_rounded, color: _primary, size: 24),
                            ),
                            if (c.active) Container(
                              width: 12, height: 12,
                              decoration: BoxDecoration(color: BookingWalkDesign.success, shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2)),
                            ),
                          ]),
                          const SizedBox(width: 12),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFF1F2937), fontWeight: FontWeight.w800, fontSize: 14)),
                              const SizedBox(height: 4),
                              Text(
                                '${c.customerPets.map((pet) => pet.name).join(', ')} • ${c.phone}',
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: _secondary, fontSize: 11.5, height: 1.25)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: c.active ? const Color(0xFFEAF7EF) : BookingWalkDesign.border,
                                  borderRadius: BorderRadius.circular(20)),
                                child: Text(c.active ? 'Active' : 'Inactive',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                    color: c.active ? const Color(0xFF15803D) : _secondary)),
                              ),
                            ],
                          )),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert_rounded, color: _secondary),
                            onSelected: (v) async {
                              if (v == 'toggle') {
                                try {
                                  await AppRepository.instance.setCustomerActive(widget.data, c.id, !c.active);
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                      content: Text(hi
                                        ? 'Cloud में बदलाव सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
                                        : 'Change was not saved to Cloud. Check your connection and retry.'),
                                    ));
                                  }
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'toggle', child: Text(c.active
                                  ? (hi ? 'सेवा रोकें' : 'Stop service')
                                  : (hi ? 'फिर शुरू करें' : 'Rejoin'))),
                            ],
                          ),
                          const Icon(Icons.chevron_right_rounded, color: _secondary, size: 19),
                        ]),
                      ),
                    ),
                  ),
                )),
            ],
          ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        onPressed: () => openAddCustomerSearch(context, widget.data),
        icon: const Icon(Icons.add_rounded),
        label: Text(hi ? 'ग्राहक जोड़ें' : 'Add customer'),
      ),
    );
  }

  Widget _customerSummary({required String label, required int count, required IconData icon, required Color color}) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE9EBEF))),
      child: Row(children: [
        Container(width: 36, height: 36,
          decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: color, size: 19)),
        const SizedBox(width: 9),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$count', style: const TextStyle(color: _secondary, fontSize: 19, fontWeight: FontWeight.w800)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _secondary.withOpacity(.72), fontSize: 11, fontWeight: FontWeight.w600)),
        ])),
      ]),
    );
  }

  Widget _customerFilter(String value, String label, int count) {
    final selected = _statusFilter == value;
    return ChoiceChip(
      showCheckmark: false,
      selected: selected,
      onSelected: (_) => setState(() => _statusFilter = value),
      label: SizedBox(width: double.infinity,
        child: Text('$label ($count)', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis)),
      labelStyle: TextStyle(color: selected ? Colors.white : _secondary, fontSize: 12, fontWeight: FontWeight.w700),
      selectedColor: _primary,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? _primary : BookingWalkDesign.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
    );
  }

  Widget _customerEmpty(String title, String subtitle) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE9EBEF))),
    child: Column(children: [
      Container(width: 48, height: 48,
        decoration: BoxDecoration(color: _softPrimary, borderRadius: BorderRadius.circular(15)),
        child: const Icon(Icons.people_outline_rounded, color: _primary, size: 25)),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(color: _secondary, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: _secondary.withOpacity(.7), fontSize: 12)),
    ]),
  );
}

class BookingsPage extends StatefulWidget {
  const BookingsPage({super.key, required this.data});
  final AppData data;

  @override
  State<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<BookingsPage> {
  final TextEditingController _search = TextEditingController();

  static const Color _primary = appOrange;
  static const Color _secondary = BookingWalkDesign.secondary;
  static const Color _softOrange = BookingWalkDesign.softPrimary;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  String _statusFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final query = _search.text.trim();
    final openCount = AppRepository.instance.openBookingCount(widget.data);
    final closedCount = widget.data.bookings.length - openCount;
    final entries = AppRepository.instance.bookingEntries(
      widget.data,
      isOpen: _statusFilter == 'active' ? true : _statusFilter == 'closed' ? false : null,
      query: query,
    );

    return ColoredBox(
      color: BookingWalkDesign.page,
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hi ? 'बुकिंग मैनेज करें' : 'Manage Bookings',
                              style: const TextStyle(
                                color: _secondary,
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.4,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              hi ? 'सभी ग्राहकों की बुकिंग एक जगह' : 'All customer bookings in one place',
                              style: TextStyle(color: _secondary.withOpacity(.68), fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: _softOrange,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: const Icon(Icons.calendar_month_rounded, color: _primary, size: 25),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _bookingSummary(
                        icon: Icons.event_available_rounded,
                        label: hi ? 'चालू' : 'Active',
                        count: openCount,
                        color: _primary,
                      )),
                      const SizedBox(width: 10),
                      Expanded(child: _bookingSummary(
                        icon: Icons.event_busy_rounded,
                        label: hi ? 'Cancelled' : 'Cancelled',
                        count: closedCount,
                        color: _secondary,
                      )),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: hi
                          ? 'डॉग, ग्राहक या मोबाइल नंबर खोजें'
                          : 'Search dog, customer or mobile number',
                      hintStyle: TextStyle(color: _secondary.withOpacity(.48), fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded, color: _primary),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded),
                              tooltip: hi ? 'खोज हटाएँ' : 'Clear search',
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                              },
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFFFDDBB)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFFFDDBB)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: _primary, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _bookingFilterChip('all', hi ? 'सभी' : 'All', entries.length),
                      const SizedBox(width: 8),
                      _bookingFilterChip('active', hi ? 'चालू' : 'Active', openCount),
                      const SizedBox(width: 8),
                      _bookingFilterChip('closed', 'Cancelled', closedCount),
                    ],
                  ),
                ],
              ),
            ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: _bookingEmpty(
                  query.isEmpty && _statusFilter == 'all'
                      ? (hi ? 'अभी कोई Booking नहीं है' : 'No bookings yet')
                      : (hi ? 'कोई Booking नहीं मिली' : 'No matching bookings found'),
                  hi ? 'नई Booking जोड़ने पर वह यहाँ दिखाई देगी।' : 'New bookings will appear here.',
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  children: [
                    for (var index = 0; index < entries.length; index++) ...[
                      if (index > 0) const SizedBox(height: 10),
                      _bookingCard(context, entries[index], hi),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bookingFilterChip(String value, String label, int count) {
    final selected = _statusFilter == value;
    return Expanded(
      child: ChoiceChip(
        showCheckmark: false,
        selected: selected,
        onSelected: (_) => setState(() => _statusFilter = value),
        label: SizedBox(
          width: double.infinity,
          child: Text('$label ($count)', textAlign: TextAlign.center,
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : _secondary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        selectedColor: _primary,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? _primary : BookingWalkDesign.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
      ),
    );
  }

  Widget _bookingCard(BuildContext context, dynamic entry, bool hi) {
    final booking = entry.booking;
    final customer = entry.customer;
    final petName = booking.petName.trim().isNotEmpty
        ? booking.petName
        : customer == null || customer.petName.trim().isEmpty
            ? (customer?.name ?? (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer unavailable'))
            : customer.petName;
    final isOpen = booking.isOpen;
    final statusColor = isOpen ? _primary : const Color(0xFF64748B);
    final subtitle = customer == null ? booking.customerId : customer.name;
    final schedule = '${booking.time}'
        '${booking.walkSession == 'both' && booking.eveningTime.isNotEmpty ? ' • ${booking.eveningTime}' : ''}';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: customer == null ? null : () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BookingDetailsPage(
              data: widget.data,
              customer: customer,
              booking: booking,
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: const Color(0xFFF1E5D9)),
            boxShadow: const [
              BoxShadow(color: Color(0x0A475569), blurRadius: 12, offset: Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: isOpen ? _softOrange : const Color(0xFFF1F3F6),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.pets_rounded,
                    color: isOpen ? _primary : _secondary.withOpacity(.65), size: 25),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(petName, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _secondary, fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _secondary.withOpacity(.72), fontSize: 12, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 10,
                      runSpacing: 5,
                      children: [
                        _bookingMeta(Icons.calendar_today_rounded, _date(booking.startDate)),
                        _bookingMeta(Icons.schedule_rounded, schedule),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: isOpen ? _softOrange : const Color(0xFFF1F3F6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isOpen ? (hi ? 'चालू' : 'ACTIVE') : 'CANCELLED',
                      style: TextStyle(color: statusColor, fontSize: 9,
                          fontWeight: FontWeight.w800, letterSpacing: .4),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Icon(Icons.chevron_right_rounded, color: _secondary.withOpacity(.55)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bookingSummary({
    required IconData icon,
    required String label,
    required int count,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFF1E5D9)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withOpacity(.11),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count', style: const TextStyle(color: _secondary, fontSize: 18, fontWeight: FontWeight.w800)),
                Text(label, style: TextStyle(color: _secondary.withOpacity(.65), fontSize: 11, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bookingMeta(IconData icon, String value) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: _primary.withOpacity(.9)),
          const SizedBox(width: 4),
          Text(value, style: TextStyle(color: _secondary.withOpacity(.65), fontSize: 10.5, fontWeight: FontWeight.w600)),
        ],
      );

  Widget _bookingEmpty(String title, String subtitle) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(color: _softOrange, borderRadius: BorderRadius.circular(22)),
                child: const Icon(Icons.event_note_rounded, color: _primary, size: 32),
              ),
              const SizedBox(height: 14),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(color: _secondary, fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: _secondary.withOpacity(.62), fontSize: 12)),
            ],
          ),
        ),
      );
}

class LiveWalkPage extends StatefulWidget {
  const LiveWalkPage({super.key, required this.data});
  final AppData data;
  @override
  State<LiveWalkPage> createState() => _LiveWalkPageState();
}
class _LiveWalkPageState extends State<LiveWalkPage> {
  Timer? timer;
  final notes = TextEditingController();
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    notes.text = widget.data.activeWalk?.notes ?? '';
    _startGps();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _startGps() async {
    final started = await WalkGpsTracker.instance.start(widget.data);
    if (!mounted) return;
    setState(() {});
    if (!started) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      final status = WalkGpsTracker.instance.status.value;
      final message = switch (status) {
        'location_disabled' => hi ? 'GPS बंद है। लोकेशन चालू करके Retry करें।' : 'GPS is turned off. Enable Location and retry.',
        'permission_denied' || 'permission_denied_forever' => hi ? 'GPS अनुमति नहीं मिली। Settings में Location अनुमति दें।' : 'Location permission is missing. Allow it in Settings.',
        'save_error' => hi ? 'GPS रूट Cloud में सेव नहीं हुआ। नेटवर्क जाँचकर Retry करें।' : 'GPS route was not saved to Cloud. Check your connection and retry.',
        _ => hi ? 'GPS शुरू नहीं हो पाया। दोबारा कोशिश करें।' : 'GPS could not start. Please retry.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        action: SnackBarAction(label: hi ? 'Retry' : 'Retry', onPressed: _startGps),
        duration: const Duration(seconds: 8),
      ));
    }
  }
  Future<void> _changeReliefCount({required bool pee, required int delta}) async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final label = pee ? (hi ? 'पेशाब (Pee)' : 'Pee') : (hi ? 'पॉटी (Poop)' : 'Poop');
    final current = widget.data.activeWalk;
    if (current == null) return;
    final count = pee ? current.peeCount : current.poopCount;
    if (delta < 0 && count == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi ? '$label की गिनती पहले से 0 है।' : '$label count is already 0.'),
      ));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'कन्फर्म करें' : 'Confirm'),
        content: Text(hi
            ? '$label की गिनती ${delta > 0 ? '1 बढ़ाएँ' : '1 घटाएँ'}?'
            : '${delta > 0 ? 'Add' : 'Remove'} one $label count?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hi ? 'हाँ, कन्फर्म करें' : 'Yes, confirm')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppRepository.instance.updateActiveWalkReliefCount(widget.data, pee: pee, delta: delta);
      if (mounted) setState(() {});
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi
          ? 'बदलाव Cloud में सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
          : 'Change was not saved to Cloud. Check your connection and retry.'),
      ));
    }
  }

  Future<void> _confirmFinish() async {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'वॉक पूरी करें?' : 'Finish this walk?'),
        content: Text(hi
            ? 'वॉक का समय, दूरी और GPS रूट हिस्ट्री में सेव हो जाएगा।'
            : 'The walk time, distance and GPS route will be saved to History.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(hi ? 'वापस जाएँ' : 'Keep walking'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hi ? 'हाँ, पूरी करें' : 'Finish walk'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _finishing) return;

    final activeWalkId = widget.data.activeWalk?.id;
    if (activeWalkId == null) return;
    setState(() => _finishing = true);
    try {
      await WalkGpsTracker.instance.stop();
      await AppRepository.instance.finishWalk(widget.data, notes: notes.text.trim());
      // Select the walk just completed, not an older finished walk in history.
      final completed = widget.data.walks.firstWhere((walk) => walk.id == activeWalkId);
      // Cloud has already confirmed completion. A local profile-preference
      // read must never turn a completed walk into a misleading save failure.
      var walkerName = AppRepository.defaultOwnerProfileName;
      try {
        walkerName = await AppRepository.instance.loadOwnerProfileName();
      } catch (_) {
        // Keep the same default shown in Settings if preferences are unavailable.
      }
      final startPoint = completed.route.isNotEmpty ? completed.route.first : null;
      final endPoint = completed.route.isNotEmpty ? completed.route.last : null;
      String coordinate(Map<String, dynamic>? point) => point == null
          ? ''
          : point['lat']!.toStringAsFixed(6) + ', ' + point['lon']!.toStringAsFixed(6);
      String locationCode(Map<String, dynamic>? point) => point == null
          ? ''
          : _fullPlusCode(point['lat']!, point['lon']!);
      if (mounted) {
        final navigator = Navigator.of(context);
        Navigator.pop(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!navigator.mounted) return;
          showModalBottomSheet<void>(
            context: navigator.context,
            useSafeArea: true,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (sheetContext) {
              final hindi = Localizations.localeOf(sheetContext).languageCode == 'hi';
              final minutes = completed.durationSeconds ~/ 60;
              final seconds = completed.durationSeconds % 60;
              final distance = completed.distanceMeters >= 1000
                  ? (completed.distanceMeters / 1000).toStringAsFixed(2) + ' km'
                  : completed.distanceMeters.toStringAsFixed(0) + ' m';
              final report = 'DOJO WALK — Walk Report\n'
                  + 'Walker: ' + walkerName + '\n'
                  + 'Pet: ' + completed.petName + '\n'
                  + 'Customer: ' + completed.customerName + '\n'
                  + 'Duration: ' + minutes.toString() + 'm ' + seconds.toString() + 's\n'
                  + 'Distance: ' + distance + '\n'
                  + 'GPS route: ' + (completed.route.isEmpty ? 'Not available' : 'Recorded (' + completed.route.length.toString() + ' points)') + '\n'
                  + (startPoint == null ? '' : 'Start location: ' + coordinate(startPoint) + '\nStart Plus Code: ' + locationCode(startPoint) + '\nStart map: https://maps.google.com/?q=' + coordinate(startPoint).replaceAll(' ', '') + '\n')
                  + (endPoint == null ? '' : 'End location: ' + coordinate(endPoint) + '\nEnd Plus Code: ' + locationCode(endPoint) + '\nEnd map: https://maps.google.com/?q=' + coordinate(endPoint).replaceAll(' ', '') + '\n')
                  + 'Notes: ' + completed.notes;
              return Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(
                    color: Theme.of(sheetContext).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ))),
                  Row(children: [
                    Expanded(child: Text(hindi ? 'वॉक पूरी हो गई!' : 'Walk Completed!',
                      style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                    IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                  ]),
                  Row(children: [
                    const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 8),
                    Text(hindi ? 'आपकी वॉक रिपोर्ट तैयार है।' : 'Your walk report is ready.'),
                  ]),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Theme.of(sheetContext).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(completed.petName, style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: _completionMetric(
                          hindi ? 'अवधि' : 'Duration',
                          minutes.toString() + 'm ' + seconds.toString() + 's',
                          Icons.timer_outlined,
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: _completionMetric(
                          hindi ? 'दूरी' : 'Distance',
                          distance,
                          Icons.route_outlined,
                        )),
                      ]),
                      const SizedBox(height: 12),
                      Text((hindi ? 'वॉकर: ' : 'Walker: ') + walkerName),
                      Text((hindi ? 'ग्राहक: ' : 'Customer: ') + completed.customerName),
                      Text((hindi ? 'शुरू हुआ: ' : 'Started: ') + formatDateTime(completed.startedAt)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: _completionMetric(
                          hindi ? 'पेशाब' : 'Pee',
                          completed.peeCount.toString(),
                          Icons.water_drop_outlined,
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: _completionMetric(
                          hindi ? 'पॉटी' : 'Poop',
                          completed.poopCount.toString(),
                          Icons.pets_outlined,
                        )),
                      ]),
                      if (startPoint != null) Text((hindi ? 'शुरुआती लोकेशन: ' : 'Start location: ') + coordinate(startPoint)),
                      if (endPoint != null) Text((hindi ? 'अंतिम लोकेशन: ' : 'End location: ') + coordinate(endPoint)),
                      if (completed.route.isNotEmpty) Text(hindi ? 'GPS रूट रिकॉर्ड उपलब्ध है' : 'GPS route recorded'),
                      if (completed.notes.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text((hindi ? 'नोट्स: ' : 'Notes: ') + completed.notes),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    onPressed: () => Share.share(report, subject: 'DOJO WALK — Walk Report'),
                    icon: const Icon(Icons.share),
                    label: Text(hindi ? 'रिपोर्ट शेयर करें' : 'Share Report'),
                  ),
                ]),
              );
            },
          );
        });
      }
    } catch (error) {
      if (!mounted) return;
      final online = await AuthService.hasInternetAccess();
      if (!mounted) return;
      setState(() => _finishing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(!online
          ? (hi ? 'इंटरनेट कनेक्शन नहीं है। वॉक अभी पूरी नहीं हुई। इंटरनेट चालू करके Finish दोबारा करें।' : 'No internet connection. The walk is still active. Reconnect and try Finish again.')
          : (hi ? 'इंटरनेट चालू है, लेकिन Cloud Server ने वॉक स्वीकार नहीं की। वॉक अभी जारी है। Retry करें।' : 'Cloud Server did not accept the walk. The walk is still active. Please retry.')),
        duration: const Duration(seconds: 8),
      ));
      await _startGps();
    }
  }

  @override
  void dispose() { timer?.cancel(); notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final w = widget.data.activeWalk;
    if (w == null) return Scaffold(body: Center(child: Text(hi ? 'कोई सक्रिय वॉक नहीं' : 'No active walk')));
    final d = BusinessTime.now().difference(w.startedAt);
    final clock = d.inHours.toString().padLeft(2, '0') + ':' +
      (d.inMinutes % 60).toString().padLeft(2, '0') + ':' + (d.inSeconds % 60).toString().padLeft(2, '0');
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Text(hi ? 'लाइव वॉक' : 'Live Walk'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          Positioned.fill(child: _LiveWalkMap(points: w.route, hi: hi, expanded: true)),
          Positioned(
            top: 12,
            left: 16,
            child: ValueListenableBuilder<String>(
              valueListenable: WalkGpsTracker.instance.status,
              builder: (context, status, _) {
                final active = status == 'tracking';
                return ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface.withOpacity(.82),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withOpacity(.55)),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.circle, size: 9, color: active ? Colors.green : Colors.orange),
                        const SizedBox(width: 7),
                        Text(active ? (hi ? 'GPS LIVE' : 'GPS LIVE') : (hi ? 'GPS जाँचें' : 'GPS CHECK'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.29,
            minChildSize: 0.19,
            maxChildSize: 0.78,
            snap: true,
            snapSizes: const [0.29, 0.52, 0.78],
            builder: (context, scrollController) => ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface.withOpacity(.91),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                    border: Border.all(color: Colors.white.withOpacity(.5)),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, -4))],
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.fromLTRB(18, 10, 18, 112 + MediaQuery.of(context).padding.bottom),
                    children: [
                      Center(child: Container(width: 42, height: 5,
                        decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(8)))),
                      const SizedBox(height: 14),
                      Row(children: [
                        const CircleAvatar(backgroundColor: appOrange, child: Icon(Icons.pets, color: Colors.white)),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(w.petName, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                          Text(w.customerName, style: const TextStyle(color: Colors.grey)),
                        ])),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: Colors.green.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
                          child: const Text('● LIVE', style: TextStyle(color: Colors.green, fontWeight: FontWeight.w800)),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      WalkProgressFlow(stage: 1, hi: hi),
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.schedule, color: appOrange, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text((hi ? 'निर्धारित समय: ' : 'Scheduled: ') + formatDateTime(w.scheduledAt),
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                      ]),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(17),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFF47B20), Color(0xFFFF9B45)]),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: appOrange.withOpacity(.22), blurRadius: 14, offset: const Offset(0, 5))],
                        ),
                        child: Column(children: [
                          Text(hi ? 'चल रहा समय' : 'ELAPSED TIME',
                            style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 3),
                          Text(clock, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: _liveMetric(hi ? 'दूरी' : 'Distance',
                          (w.distanceMeters / 1000).toStringAsFixed(2) + ' km', Icons.route)),
                        const SizedBox(width: 10),
                        Expanded(child: _liveMetric(hi ? 'GPS पॉइंट' : 'GPS points',
                          w.route.length.toString(), Icons.location_on_outlined)),
                      ]),
                      const SizedBox(height: 12),
                      Card(child: Padding(padding: const EdgeInsets.all(14), child: ValueListenableBuilder<String>(
                        valueListenable: WalkGpsTracker.instance.status,
                        builder: (context, status, _) {
                          final message = status == 'tracking'
                              ? (hi ? 'GPS ट्रैकिंग चालू है।' : 'GPS tracking is active.')
                              : status == 'location_disabled'
                                  ? (hi ? 'फोन की Location बंद है।' : 'Phone Location is turned off.')
                                  : status == 'permission_denied'
                                      ? (hi ? 'Location अनुमति नहीं मिली।' : 'Location permission was denied.')
                                      : status == 'permission_denied_forever'
                                          ? (hi ? 'App Settings में Location अनुमति दें।' : 'Allow Location in App Settings.')
                                          : status == 'save_error'
                                              ? (hi ? 'GPS point Cloud में सेव नहीं हुआ।' : 'GPS point could not be saved to Cloud.')
                                              : status == 'stream_error'
                                                  ? (hi ? 'GPS stream में समस्या आई।' : 'GPS stream error.')
                                                  : (hi ? 'GPS signal का इंतज़ार है…' : 'Waiting for GPS signal…');
                          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(hi ? 'GPS स्थिति' : 'GPS status', style: const TextStyle(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            Text(message),
                            if (status != 'tracking')
                              Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                                onPressed: () async {
                                  if (status == 'location_disabled') {
                                    await Geolocator.openLocationSettings();
                                  } else if (status == 'permission_denied_forever') {
                                    await Geolocator.openAppSettings();
                                  } else {
                                    await _startGps();
                                  }
                                },
                                icon: const Icon(Icons.gps_fixed),
                                label: Text(hi ? 'GPS Retry' : 'Retry GPS'),
                              )),
                          ]);
                        },
                      ))),
                      TextField(
                        controller: notes,
                        maxLines: 3,
                        onChanged: (value) => unawaited(AppRepository.instance.updateActiveWalkNotes(widget.data, value)),
                        decoration: InputDecoration(
                          labelText: hi ? 'वॉक नोट्स' : 'Walk notes',
                          helperText: hi ? 'नोट्स अपने आप सेव होते हैं।' : 'Notes save automatically.',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(hi ? 'पेशाब और पॉटी' : 'Pee & Poop',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: _reliefCounter(
                          label: hi ? 'पेशाब (Pee)' : 'Pee', count: w.peeCount, icon: Icons.water_drop_outlined,
                          onMinus: () => _changeReliefCount(pee: true, delta: -1),
                          onPlus: () => _changeReliefCount(pee: true, delta: 1))),
                        const SizedBox(width: 10),
                        Expanded(child: _reliefCounter(
                          label: hi ? 'पॉटी (Poop)' : 'Poop', count: w.poopCount, icon: Icons.pets,
                          onMinus: () => _changeReliefCount(pee: false, delta: -1),
                          onPlus: () => _changeReliefCount(pee: false, delta: 1))),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface.withOpacity(.88),
                border: Border(top: BorderSide(color: Colors.white.withOpacity(.55))),
              ),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                ),
                onPressed: _finishing ? null : _confirmFinish,
                icon: _finishing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle),
                label: Text(_finishing ? (hi ? 'सेव हो रहा है…' : 'Saving…') : (hi ? 'वॉक पूरी करें' : 'Finish walk')),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _reliefCounter({required String label, required int count, required IconData icon,
  required VoidCallback onMinus, required VoidCallback onPlus}) => Card(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: appOrange, size: 19),
        const SizedBox(width: 5),
        Flexible(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700),
          overflow: TextOverflow.ellipsis)),
      ]),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(onPressed: onMinus, tooltip: 'Minus', icon: const Icon(Icons.remove_circle_outline)),
        Text('$count', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        IconButton(onPressed: onPlus, tooltip: 'Plus', icon: const Icon(Icons.add_circle_outline, color: appOrange)),
      ]),
    ]),
  ),
);

Widget _completionMetric(String label, String value, IconData icon) =>
  Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    decoration: BoxDecoration(
      color: appOrange.withOpacity(.09),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(children: [
      Icon(icon, color: appOrange, size: 20),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      ])),
    ]),
  );

Widget _liveMetric(String label, String value, IconData icon) => Card(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    child: Row(children: [
      Icon(icon, color: appOrange),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ])),
    ]),
  ),
);

class _LiveWalkMap extends StatelessWidget {
  const _LiveWalkMap({required this.points, required this.hi, this.expanded = false});
  final List<Map<String, dynamic>> points;
  final bool hi;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Container(
        height: expanded ? double.infinity : 280,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_searching, size: 42, color: appOrange),
              const SizedBox(height: 10),
              Text(hi ? 'GPS लोकेशन का इंतज़ार है…' : 'Waiting for GPS location…'),
              const SizedBox(height: 4),
              Text(
                hi ? 'लोकेशन मिलते ही लाइव मैप दिखेगा।' : 'The live map will appear when GPS is available.',
                style: const TextStyle(color: Colors.black54),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final locations = points
        .map((point) => LatLng(point['lat']!, point['lon']!))
        .toList(growable: false);
    final center = locations.last;
    final hasRouteExtent = locations.length >= 2 && locations.any((point) =>
        (point.latitude - locations.first.latitude).abs() > 0.00001 ||
        (point.longitude - locations.first.longitude).abs() > 0.00001);

    return SizedBox(
      height: expanded ? double.infinity : 300,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: FlutterMap(
          options: hasRouteExtent
              ? MapOptions(
                  initialCenter: center,
                  initialZoom: 16,
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints(locations),
                    padding: const EdgeInsets.all(36),
                  ),
                )
              : MapOptions(initialCenter: center, initialZoom: 16),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.dojowalk.walk_manager_pro',
            ),
            if (locations.length >= 2)
              PolylineLayer(polylines: [
                Polyline(
                  points: locations,
                  color: appOrange,
                  strokeWidth: 5,
                ),
              ]),
            MarkerLayer(markers: [
              Marker(
                point: locations.first,
                width: 42,
                height: 42,
                child: const Icon(Icons.trip_origin, color: Colors.green, size: 30),
              ),
              if (locations.length > 1)
                Marker(
                  point: locations.last,
                  width: 42,
                  height: 42,
                  child: const Icon(Icons.my_location, color: Colors.red, size: 30),
                ),
            ]),
            const RichAttributionWidget(
              attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
            ),
          ],
        ),
      ),
    );
  }
}

class _WalkTile extends StatefulWidget {
  const _WalkTile({required this.item, required this.data, required this.start, required this.unavailable});
  final ({WalkCustomer customer, DateTime at}) item;
  final AppData data;
  final VoidCallback start;
  final Future<void> Function(String reason) unavailable;
  @override
  State<_WalkTile> createState() => _WalkTileState();
}

class _WalkTileState extends State<_WalkTile> {
  Timer? _statusTimer;
  @override
  void initState() {
    super.initState();
    _statusTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }
  @override
  void dispose() { _statusTimer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = widget.item.customer; final at = widget.item.at;
    final date = DateUtils.isSameDay(at, BusinessTime.now()) ? (hi ? 'आज' : 'Today') : at.day.toString() + '/' + at.month.toString();
    final clock = formatClock(at);
    final late = isWalkLate(at, BusinessTime.now());
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
      leading: CircleAvatar(radius: 25, backgroundColor: appOrange.withOpacity(.12),
        child: const Icon(Icons.pets, color: appOrange)),
      title: Text(c.petName.isEmpty ? c.name : c.petName,
        style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c.name + ' • ' + date + ' • ' + clock),
        Text('Booking ID: ${c.bookingId.isEmpty ? '-' : c.bookingId} • Customer ID: ${c.id} • Pet ID: ${c.pets.isNotEmpty ? c.pets.first.id : '-'}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.blueGrey)),
        const SizedBox(height: 7),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: (late ? Colors.deepOrange : Colors.blueGrey).withOpacity(.10),
            borderRadius: BorderRadius.circular(20)),
          child: Text(late ? (hi ? 'लेट (Late)' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled'),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
              color: late ? Colors.deepOrange : Colors.blueGrey)),
        ),
      ]),
      isThreeLine: true,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: hi ? 'वॉक शुरू करें' : 'Start walk', onPressed: widget.start,
          icon: const Icon(Icons.play_circle_fill, color: appOrange, size: 30)),
        PopupMenuButton<String>(
          tooltip: hi ? 'अन्य विकल्प' : 'More options',
          onSelected: (value) async {
            if (value != 'unavailable') return;
            final reason = await _askUnavailableReason(context, hi);
            if (reason == null || reason.trim().isEmpty || !context.mounted) return;
            final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
              title: const Text('Confirm Customer Unavailable'),
              content: Text((c.petName.isEmpty ? c.name : c.petName) + ' will be marked Customer Unavailable for this scheduled walk.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'वापस जाएँ' : 'Cancel')),
                FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hi ? 'कन्फर्म करें' : 'Confirm')),
              ],
            ));
            if (confirmed == true && context.mounted) {
              try {
                await widget.unavailable(reason.trim());
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(hi
                      ? 'यह बदलाव Cloud में सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
                      : 'This change was not saved to Cloud. Check your connection and retry.'),
                  ));
                }
              }
            }
          },
          itemBuilder: (_) => [PopupMenuItem(value: 'unavailable',
            child: Text(hi ? 'Customer Unavailable' : 'Customer Unavailable'))],
        ),
      ]),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalkDetailsPage.scheduled(
        customer: c, at: at, data: widget.data, start: (_, __) => widget.start(),
      )))));
  }
}

Future<String?> _askUnavailableReason(BuildContext context, bool hi) async {
  final controller = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(hi ? 'कस्टमर उपलब्ध नहीं' : 'Customer Unavailable'),
      content: TextField(
        controller: controller, autofocus: true, maxLines: 3,
        decoration: InputDecoration(
          labelText: hi ? 'कारण लिखें' : 'Reason',
          hintText: hi ? 'जैसे: घर पर कोई नहीं था' : 'e.g. Nobody was home',
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext),
          child: Text(hi ? 'रद्द करें' : 'Cancel')),
        FilledButton(onPressed: () {
          if (controller.text.trim().isNotEmpty) Navigator.pop(dialogContext, controller.text.trim());
        }, child: Text(hi ? 'सेव करें' : 'Save')),
      ],
    ),
  );
  controller.dispose();
  return reason;
}



class RejoiningBookingPage extends StatefulWidget {
  const RejoiningBookingPage({super.key, required this.data, required this.customer});
  final AppData data;
  final WalkCustomer customer;
  @override
  State<RejoiningBookingPage> createState() => _RejoiningBookingPageState();
}

class _RejoiningBookingPageState extends State<RejoiningBookingPage> {
  String selectedPetId = '';
  String plan = 'monthly_both';
  String session = 'morning';
  final firstWalkTime = TextEditingController();
  final secondWalkTime = TextEditingController();
  final thirdWalkTime = TextEditingController(text: '13:00');
  final fourthWalkTime = TextEditingController(text: '19:00');
  DateTime startDate = BusinessTime.now();
  DateTime temporaryEndDate = BusinessTime.now().add(const Duration(days: 29));
  int temporaryWalkCount = 1;
  int temporaryDuration = 30;
  bool sundayEnabled = false;
  String sundaySession = 'morning';
  String bookingPaymentStatus = 'pay_later';
  String bookingPaymentMethod = 'cash';
  final TextEditingController bookingPaidAmount = TextEditingController();
  final TextEditingController rebookingCouponCode = TextEditingController();
  Map<String, dynamic>? publishedQuote;
  String? quoteError;
  String? pendingBookingId;
  DateTime? pendingBookingCreatedAt;
  bool quoteLoading = false;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    selectedPetId = widget.customer.customerPets.first.id;
    firstWalkTime.text = widget.customer.time;
    secondWalkTime.text = widget.customer.eveningTime.isNotEmpty ? widget.customer.eveningTime : '18:00';
    final existingTimes = widget.customer.customTimes;
    if (existingTimes.isNotEmpty) firstWalkTime.text = existingTimes[0];
    if (existingTimes.length >= 2) secondWalkTime.text = existingTimes[1];
    if (existingTimes.length >= 3) thirdWalkTime.text = existingTimes[2];
    if (existingTimes.length >= 4) fourthWalkTime.text = existingTimes[3];
  }

  @override
  void dispose() {
    bookingPaidAmount.dispose();
    rebookingCouponCode.dispose();
    firstWalkTime.dispose();
    secondWalkTime.dispose();
    thirdWalkTime.dispose();
    fourthWalkTime.dispose();
    super.dispose();
  }

  void _invalidateQuote() {
    publishedQuote = null;
    quoteError = null;
    pendingBookingId = null;
    pendingBookingCreatedAt = null;
  }

  String _dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  DateTime _monthlyEndDate(DateTime start) {
    final nextMonth = DateTime(start.year, start.month + 1, 1);
    final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
    final renewal = DateTime(nextMonth.year, nextMonth.month, start.day.clamp(1, lastDay).toInt());
    return renewal.subtract(const Duration(days: 1));
  }

  Future<void> _calculateQuote({
    required int walks,
    required int duration,
    required bool temporary,
  }) async {
    setState(() { quoteLoading = true; quoteError = null; publishedQuote = null; });
    try {
      final start = DateTime(startDate.year, startDate.month, startDate.day);
      final end = temporary
          ? DateTime(temporaryEndDate.year, temporaryEndDate.month, temporaryEndDate.day)
          : _monthlyEndDate(start);
      if (temporary && end.isBefore(start)) {
        throw ArgumentError(Localizations.localeOf(context).languageCode == 'hi'
            ? 'अंतिम तारीख, शुरू होने की तारीख के बाद रखें।'
            : 'End date must be on or after the start date.');
      }
      final result = await AuthService.instance.postAuthenticatedJson(
        '/v1/billing/quotes',
        {
          'customerId': widget.customer.id,
          'bookingType': temporary ? 'temporary' : 'monthly',
          'walksPerDay': walks,
          'walkDurationMinutes': duration,
          'billingPeriodStart': _dateKey(start),
          if (temporary) 'billingPeriodEnd': _dateKey(end),
          'sundayAddonSelected': !temporary && sundayEnabled,
          if (rebookingCouponCode.text.trim().isNotEmpty)
            'couponCode': rebookingCouponCode.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        publishedQuote = Map<String, dynamic>.from(result);
        quoteLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { quoteError = error.toString(); quoteLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = widget.customer;
    final selectedPet = c.customerPets.firstWhere((pet) => pet.id == selectedPetId, orElse: () => c.customerPets.first);
    final temporary = plan == 'temporary';
    final once = plan == 'monthly_once';
    final triple = plan == 'monthly_triple';
    final quad = plan == 'monthly_quad';
    final monthlyWalks = once ? 1 : plan == 'monthly_both' ? 2 : triple ? 3 : 4;
    final walks = temporary ? temporaryWalkCount : monthlyWalks;
    final duration = temporary ? temporaryDuration : 30;
    final days = temporary ? [1, 2, 3, 4, 5, 6, 7] : [
      ...c.days.where((day) => day != 7),
      if (sundayEnabled) 7,
    ]..sort();
    final quote = publishedQuote;
    final quotedTotal = (quote?['finalAmount'] as num?)?.toInt();
    final received = bookingPaymentStatus == 'pay_later'
        ? 0 : (int.tryParse(bookingPaidAmount.text.trim()) ?? 0);

    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'नई Booking जोड़ें' : 'Add Booking')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.pets)),
          title: Text(c.name), subtitle: Text('${selectedPet.name} • ${c.phone}'))),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: selectedPetId,
          isExpanded: true,
          decoration: InputDecoration(labelText: hi ? 'इस Booking के लिए डॉग चुनें' : 'Choose dog for this booking'),
          items: c.customerPets.map((pet) => DropdownMenuItem(value: pet.id, child: Text(pet.name))).toList(),
          onChanged: (value) => setState(() { selectedPetId = value ?? selectedPetId; _invalidateQuote(); }),
        ),
        const SizedBox(height: 8),
        Text(
          hi ? 'Booking सिर्फ़ Save करने पर बनेगी। ग्राहक का मौजूदा रिकॉर्ड नहीं बदलेगा।' : 'The new booking is created only when you save. The existing customer record is not replaced.',
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
        ),
        const SizedBox(height: 12),
        Text(hi ? 'नया प्लान चुनें' : 'Choose a new plan', style: Theme.of(context).textTheme.titleMedium),
        RadioListTile<String>(value: 'monthly_both', groupValue: plan, onChanged: (v) => setState(() { plan = v!; _invalidateQuote(); }), title: Text(hi ? 'सुबह + शाम' : 'Morning + Evening')),
        RadioListTile<String>(value: 'monthly_once', groupValue: plan, onChanged: (v) => setState(() { plan = v!; _invalidateQuote(); }), title: Text(hi ? 'रोज़ एक वॉक' : 'One walk daily')),
        RadioListTile<String>(value: 'monthly_triple', groupValue: plan, onChanged: (v) => setState(() { plan = v!; _invalidateQuote(); }), title: Text(hi ? 'रोज़ 3 वॉक' : 'Three walks daily')),
        RadioListTile<String>(value: 'monthly_quad', groupValue: plan, onChanged: (v) => setState(() { plan = v!; _invalidateQuote(); }), title: Text(hi ? 'रोज़ 4 वॉक' : 'Four walks daily')),
        RadioListTile<String>(value: 'temporary', groupValue: plan, onChanged: (v) => setState(() { plan = v!; _invalidateQuote(); }), title: Text(hi ? 'टेम्पररी पैकेज (एक बार)' : 'Temporary package (one-time)')),
        if (temporary) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            value: temporaryWalkCount,
            decoration: InputDecoration(labelText: hi ? 'रोज़ कितनी वॉक' : 'Walks per day'),
            items: [1, 2, 3, 4].map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(),
            onChanged: (v) => setState(() { temporaryWalkCount = v ?? 1; _invalidateQuote(); }),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            value: temporaryDuration,
            decoration: InputDecoration(labelText: hi ? 'हर वॉक की अवधि' : 'Duration per walk'),
            items: [15, 20, 30, 45, 60, 90].map((v) => DropdownMenuItem(value: v, child: Text('$v min'))).toList(),
            onChanged: (v) => setState(() { temporaryDuration = v ?? 30; _invalidateQuote(); }),
          ),
        ],
        if (once) ...[
          const Divider(),
          Text(hi ? 'रोज़ का समय' : 'Daily session'),
          RadioListTile<String>(value: 'morning', groupValue: session, onChanged: (v) => setState(() { session = v!; _invalidateQuote(); }), title: Text(hi ? 'सुबह' : 'Morning')),
          RadioListTile<String>(value: 'evening', groupValue: session, onChanged: (v) => setState(() { session = v!; _invalidateQuote(); }), title: Text(hi ? 'शाम' : 'Evening')),
        ],
        if (temporary || triple || quad) ...[
          const Divider(),
          Text(hi ? 'हर वॉक का अलग समय (24 घंटे)' : 'Set each walk time (24-hour format)'),
          if (temporary)
            TextField(controller: firstWalkTime, onChanged: (_) => setState(_invalidateQuote), decoration: InputDecoration(labelText: hi ? 'पहली वॉक (HH:mm)' : 'First walk (HH:mm)')),
          if (temporary && walks >= 2)
            TextField(controller: secondWalkTime, onChanged: (_) => setState(_invalidateQuote), decoration: InputDecoration(labelText: hi ? 'दूसरी वॉक (HH:mm)' : 'Second walk (HH:mm)')),
          if (walks >= 3)
            TextField(controller: thirdWalkTime, onChanged: (_) => setState(_invalidateQuote), decoration: InputDecoration(labelText: hi ? 'तीसरी वॉक (HH:mm)' : 'Third walk (HH:mm)')),
          if (walks >= 4)
            TextField(controller: fourthWalkTime, onChanged: (_) => setState(_invalidateQuote), decoration: InputDecoration(labelText: hi ? 'चौथी वॉक (HH:mm)' : 'Fourth walk (HH:mm)')),
        ],
        ListTile(
          title: Text(hi ? 'शुरू होने की तारीख' : 'Start date'),
          subtitle: Text(_dateKey(startDate)),
          trailing: const Icon(Icons.calendar_month),
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: startDate,
              firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (picked != null) setState(() { startDate = DateTime(picked.year, picked.month, picked.day); if (temporaryEndDate.isBefore(startDate)) temporaryEndDate = startDate.add(const Duration(days: 29)); _invalidateQuote(); });
          },
        ),
        if (temporary)
          ListTile(
            title: Text(hi ? 'अंतिम तारीख' : 'End date'),
            subtitle: Text(_dateKey(temporaryEndDate)),
            trailing: const Icon(Icons.event),
            onTap: () async {
              final picked = await showDatePicker(context: context,
                initialDate: temporaryEndDate.isBefore(startDate) ? startDate : temporaryEndDate,
                firstDate: startDate, lastDate: startDate.add(const Duration(days: 366)));
              if (picked != null) setState(() { temporaryEndDate = DateTime(picked.year, picked.month, picked.day); _invalidateQuote(); });
            },
          ),
        if (!temporary) ...[
          CheckboxListTile(value: sundayEnabled, onChanged: (v) => setState(() { sundayEnabled = v ?? false; _invalidateQuote(); }),
            title: Text(hi ? 'रविवार की वॉक भी रखें (Sunday Add-on)' : 'Include Sunday walks (Sunday Add-on)')),
          if (sundayEnabled)
            DropdownButtonFormField<String>(value: sundaySession,
              decoration: InputDecoration(labelText: hi ? 'रविवार का समय' : 'Sunday session'),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'केवल सुबह' : 'Morning only')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'केवल शाम' : 'Evening only')),
                DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह + शाम' : 'Morning + Evening')),
              ], onChanged: (v) => setState(() { sundaySession = v ?? 'morning'; _invalidateQuote(); })),
        ] else
          ListTile(leading: const Icon(Icons.check_circle, color: Colors.green),
            title: Text(hi ? 'रविवार बिल योग्य दिन में शामिल है' : 'Sundays remain billable service days')),
        const SizedBox(height: 10),
        TextField(
          controller: rebookingCouponCode,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(_invalidateQuote),
          decoration: InputDecoration(
            labelText: hi ? 'कूपन कोड (वैकल्पिक)' : 'Coupon code (optional)',
            helperText: hi ? 'कूपन की पात्रता सर्वर जाँचेगा।' : 'Coupon eligibility is verified by the server.',
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: quoteLoading ? null : () => _calculateQuote(
            walks: walks, duration: duration, temporary: temporary,
          ),
          icon: quoteLoading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.calculate_outlined),
          label: Text(quoteLoading ? (hi ? 'गणना हो रही है…' : 'Calculating…') : (hi ? 'प्रकाशित कीमत निकालें' : 'Calculate published price')),
        ),
        if (quoteError != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(quoteError!, style: const TextStyle(color: Colors.red))),
        if (quote != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${quote['planName'] ?? ''} • ${quote['walksPerDay']} ${hi ? 'वॉक/दिन' : 'walks/day'} • ${quote['duration']} min',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
                if (temporary) ...[
                  Text('${hi ? 'पैकेज प्रति दिन' : 'Daily package'}: ₹${quote['unitPrice']}'),
                  Text('${hi ? 'बिल योग्य दिन' : 'Billable days'}: ${quote['billableDays']}'),
                  Text('${hi ? 'अतिरिक्त छुट्टियाँ हटाईं' : 'Additional holidays excluded'}: ${(quote['holidayDates'] as List? ?? const []).length}'),
                ],
                Text('${hi ? 'प्लान कीमत' : 'Plan amount'}: ₹${quote['originalAmount']}'),
                if ((quote['sundayAddonAmount'] as num? ?? 0) > 0)
                  Text('${hi ? 'Sunday Add-on' : 'Sunday Add-on'}: ₹${quote['sundayAddonAmount']}'),
                Text('${hi ? 'छूट' : 'Discount'}: ₹${quote['discountAmount'] ?? 0}'),
                if ((quote['couponCode'] as String?)?.isNotEmpty == true)
                  Text('${hi ? 'कूपन लागू' : 'Coupon applied'}: ${quote['couponCode']}'),
                const Divider(),
                Text('${hi ? 'कुल देय' : 'Total payable'}: ₹${quote['finalAmount']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ]),
            ),
          ),
        ],
        const Divider(),
        Text(hi ? 'पेमेंट जानकारी' : 'Payment details', style: Theme.of(context).textTheme.titleMedium),
        DropdownButtonFormField<String>(
          value: bookingPaymentStatus,
          decoration: InputDecoration(labelText: hi ? 'पेमेंट स्थिति' : 'Payment status'),
          items: [
            DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
            DropdownMenuItem(value: 'partial', child: Text(hi ? 'Advance – कुछ रकम मिली' : 'Advance – partial amount received')),
            DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस मिली' : 'Paid – fully paid')),
          ],
          onChanged: (v) => setState(() { bookingPaymentStatus = v ?? 'pay_later'; }),
        ),
        if (bookingPaymentStatus != 'pay_later') ...[
          DropdownButtonFormField<String>(
            value: bookingPaymentMethod,
            decoration: InputDecoration(labelText: hi ? 'पेमेंट का तरीका' : 'Payment method'),
            items: [
              DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
              DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI (सिर्फ रिकॉर्ड)' : 'Online UPI (record only)')),
            ],
            onChanged: (v) => setState(() => bookingPaymentMethod = v ?? 'cash'),
          ),
          TextField(controller: bookingPaidAmount, keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: hi ? 'मिली हुई रकम (₹)' : 'Amount received (₹)')),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving || quoteLoading || quote == null ? null : () async {
            if (quotedTotal == null) return;
            if (bookingPaymentStatus == 'paid' && received != quotedTotal) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Paid के लिए पूरी उद्धृत रकम दर्ज करें।' : 'Enter the exact quoted total for Paid.')));
              return;
            }
            if (bookingPaymentStatus == 'partial' && (received <= 0 || received >= quotedTotal)) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Advance रकम कुल कीमत से कम और शून्य से अधिक होनी चाहिए।' : 'Advance must be greater than zero and less than the quoted total.')));
              return;
            }
            if (received > quotedTotal) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'मिली हुई रकम कुल कीमत से अधिक नहीं हो सकती।' : 'Received amount cannot exceed the quoted total.')));
              return;
            }
            if (temporary && temporaryEndDate.isBefore(startDate)) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'अंतिम तारीख सही चुनें।' : 'Choose a valid end date.')));
              return;
            }
            final configuredTimes = <String>[
              if (walks >= 1) (temporary ? firstWalkTime.text.trim() : (once && session == 'evening' ? (c.eveningTime.isNotEmpty ? c.eveningTime : c.time) : c.time)),
              if (walks >= 2) (temporary ? secondWalkTime.text.trim() : (c.eveningTime.isNotEmpty ? c.eveningTime : '18:00')),
              if (walks >= 3) thirdWalkTime.text.trim(),
              if (walks >= 4) fourthWalkTime.text.trim(),
            ];
            bool validTime(String value) {
              final parts = value.split(':');
              if (parts.length != 2) return false;
              final hour = int.tryParse(parts[0]);
              final minute = int.tryParse(parts[1]);
              return hour != null && hour >= 0 && hour <= 23 && minute != null && minute >= 0 && minute <= 59;
            }
            if (configuredTimes.length != walks || configuredTimes.any((slot) => !validTime(slot)) || configuredTimes.toSet().length != configuredTimes.length) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'हर वॉक के लिए सही और अलग समय दर्ज करें।' : 'Enter a valid, unique time for every walk.')));
              return;
            }
            setState(() => saving = true);
            final effectiveSession = walks == 1 ? (session == 'evening' ? 'evening' : 'morning') : 'both';
            final periodStart = DateTime(startDate.year, startDate.month, startDate.day);
            final periodEnd = DateTime.parse(quote['periodEnd'].toString());
            final bookingCreatedAt = pendingBookingCreatedAt ??= BusinessTime.now();
            final booking = WalkBooking(
              id: pendingBookingId ??= nextNumericId(NumericIdCategory.booking, widget.data.bookings.map((item) => item.id)),
              customerId: c.id,
              billingPlan: temporary ? 'temporary' : plan,
              startDate: periodStart,
              endDate: temporary ? DateTime(temporaryEndDate.year, temporaryEndDate.month, temporaryEndDate.day) : null,
              fee: (quote['unitPrice'] as num?)?.toInt() ?? quotedTotal,
              petId: selectedPet.id, petName: selectedPet.name,
              days: days,
              time: configuredTimes.first,
              eveningTime: walks >= 2 ? configuredTimes[1] : '',
              walkSession: effectiveSession,
              sundaySession: temporary ? 'both' : sundayEnabled ? sundaySession : 'off',
              durationMinutes: duration,
              customTimes: configuredTimes,
              createdAt: bookingCreatedAt,
            );
            try {
              await AppRepository.instance.createExistingCustomerBookingBillBundle(
                widget.data,
                c,
                booking: booking,
                bookingType: temporary ? 'temporary' : 'monthly',
                pricingVersionId: quote['pricingVersionId'].toString(),
                planId: quote['planId'].toString(),
                billingPeriodStart: periodStart,
                billingPeriodEnd: periodEnd,
                initialPaymentAmount: received,
                initialPaymentMethod: bookingPaymentMethod,
                couponCode: rebookingCouponCode.text.trim(),
                sundayAddonSelected: !temporary && sundayEnabled,
                sundayAddonVersionId: quote['sundayAddonVersionId']?.toString(),
                expectedFinalAmount: quotedTotal,
              );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? '${selectedPet.name} की नई Booking और Bill सेव हो गए।' : 'New booking and bill for ${selectedPet.name} were saved.')));
              Navigator.pop(context);
            } catch (error) {
              if (!mounted) return;
              setState(() => saving = false);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
            }
          },
          icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save),
          label: Text(saving ? (hi ? 'सेव हो रहा है…' : 'Saving…') : (hi ? 'नई Booking और Bill सेव करें' : 'Save booking and bill')),
        ),
      ]),
    );
  }
}

void openAddCustomerSearch(BuildContext context, AppData data) {
  Navigator.push(context, MaterialPageRoute(
    builder: (_) => AddCustomerSearchPage(data: data),
  ));
}

class AddCustomerSearchPage extends StatefulWidget {
  const AddCustomerSearchPage({super.key, required this.data});
  final AppData data;
  @override
  State<AddCustomerSearchPage> createState() => _AddCustomerSearchPageState();
}

class _AddCustomerSearchPageState extends State<AddCustomerSearchPage> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<WalkCustomer> get matches {
    final query = search.text.trim().toLowerCase();
    if (query.isEmpty) return [];
    return AppRepository.instance.customersMatchingQuery(
      widget.data, query: query,
    );
  }

  void _addNew() {
    final raw = search.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    _edit(context, widget.data, null,
      initialPhone: digits.length == 10 ? digits : '');
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final results = matches;
    final query = search.text.trim();
    final secondary = Theme.of(context).colorScheme.secondary;
    final onSecondary = Theme.of(context).colorScheme.onSecondary;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'ग्राहक जोड़ें' : 'Add Customer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: search,
          autofocus: true,
          cursorColor: secondary,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hi ? 'मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम खोजें' : 'Search mobile number, customer name or dog name',
            hintText: hi ? 'मोबाइल नंबर / ग्राहक का नाम / डॉग का नाम' : 'Mobile number / customer name / dog name',
            labelStyle: TextStyle(color: secondary),
            floatingLabelStyle: TextStyle(color: secondary),
            prefixIcon: Icon(Icons.search, color: secondary),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary.withOpacity(0.65)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (query.isEmpty)
          Text(hi ? 'ग्राहक का मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम लिखें।' : 'Enter a mobile number, customer name or dog name to find an existing customer.')
        else if (results.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(hi ? 'कोई पुराना ग्राहक नहीं मिला। नया ग्राहक जोड़ सकते हैं।' : 'No existing customer found. You can add a new customer.'),
          ))
        else ...[
          Text(hi ? 'मिले हुए ग्राहक' : 'Matching customers',
            style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ...results.map((customer) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.pets)),
            title: Text(customer.name.isEmpty ? customer.phone : customer.name),
            subtitle: Text('${customer.phone} • ${customer.customerPets.map((pet) => pet.name).join(', ')}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => RejoiningBookingPage(data: widget.data, customer: customer),
            )),
          ))),
        ],
        const SizedBox(height: 12),
        if (query.isNotEmpty)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: secondary,
              foregroundColor: onSecondary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _addNew,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(results.isEmpty
              ? (hi ? 'नया ग्राहक जोड़ें' : 'Add New Customer')
              : (hi ? 'इनमें से कोई नहीं – नया जोड़ें' : 'None of these – Add New')),
          )),
      ]),
    );
  }
}

Future<void> _edit(BuildContext context, AppData data, WalkCustomer? old, {String initialPhone = ''}) async {
  final hi = Localizations.localeOf(context).languageCode == 'hi';
  // Fetch active owner-configured discounts for new-customer onboarding.
  // The Worker remains authoritative for final eligibility and discount value.
  var onboardingDiscounts = <Map<String, dynamic>>[];
  if (old == null) {
    try {
      final response = await AuthService.instance.getAuthenticatedJson('/v1/billing/discounts');
      final now = BusinessTime.now();
      onboardingDiscounts = (response['discounts'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) {
            final status = item['status']?.toString();
            final effective = DateTime.tryParse(item['effectiveAt']?.toString() ?? '');
            final expiryRaw = item['expiresAt']?.toString();
            final expiry = expiryRaw == null ? null : DateTime.tryParse(expiryRaw);
            return ['active', 'scheduled'].contains(status) &&
                effective != null && !effective.isAfter(now) &&
                (expiry == null || !expiry.isBefore(now)) &&
                item['config'] is Map;
          }).toList();
    } catch (_) {
      // Onboarding remains available when discounts cannot be loaded.
    }
  }
  final name = TextEditingController(text: old?.name ?? '');
  final phone = TextEditingController(text: old?.phone ?? initialPhone);
  final addressFlat = TextEditingController(text: old?.addressFlat ?? '');
  final addressSociety = TextEditingController(text: old?.addressSociety ?? '');
  final addressCity = TextEditingController(text: old?.addressCity.isNotEmpty == true ? old!.addressCity : 'Greater Noida West');
  final addressPin = TextEditingController(text: old?.addressPin ?? '');
  String? addressArea = old?.addressArea.isNotEmpty == true ? old!.addressArea : null;
  final extraPetNames = <TextEditingController>[];
  final pet = TextEditingController(text: old?.petName ?? '');
  final breed = TextEditingController(text: old?.breed ?? '');
  final age = TextEditingController(text: old == null ? '' : old.age.toString());
  String selectedSession = old?.walkSession ?? 'both';
  String selectedBillingPlan = ['monthly_once', 'monthly_triple', 'monthly_quad', 'temporary'].contains(old?.billingPlan) ? old!.billingPlan : 'monthly_both';
  WalkBooking? existingCustomerBooking;
  if (old != null && old.bookingId.isNotEmpty) {
    for (final booking in AppRepository.instance.bookingsForCustomer(data, old.id)) {
      if (booking.id == old.bookingId) {
        existingCustomerBooking = booking;
        break;
      }
    }
  }
  DateTime temporaryStartDate = existingCustomerBooking?.startDate ?? BusinessTime.now();
  DateTime? temporaryEndDate = existingCustomerBooking?.endDate;
  int temporaryWalkCount = existingCustomerBooking?.customTimes.length == 4
      ? 4 : existingCustomerBooking?.customTimes.length == 3
          ? 3 : existingCustomerBooking?.walkSession == 'both' ? 2 : 1;
  final onboardingCouponCode = TextEditingController();
  String selectedOnboardingDiscountId = '';
  String initialPaymentStatus = 'pay_later';
  String initialPaymentMethod = 'cash';
  bool manualPaymentAmount = false;
  final initialPaidAmount = TextEditingController();
  final initialPaymentReference = TextEditingController();
  String selectedSundaySession = old?.sundaySession ?? (old?.billingPlan == 'temporary' ? 'both' : 'off');
  final time = TextEditingController(text: old?.time ?? '07:00');
  // Evening-only customers store their selected evening clock in the time field.
  // Restore it into the visible evening picker when editing.
  final eveningTime = TextEditingController(
    text: old == null
        ? '18:00'
        : selectedSession == 'evening'
            ? old.time
            : (old.eveningTime.trim().isNotEmpty ? old.eveningTime : '18:00'),
  );
  final thirdWalkTime = TextEditingController(text: old?.customTimes.length == 3 ? old!.customTimes[2] : '13:00');
  final fourthWalkTime = TextEditingController(text: old?.customTimes.length == 4 ? old!.customTimes[3] : '19:00');
  final fee = TextEditingController(
    text: old == null
        ? BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString()
        : old.fee.toString(),
  );
  final duration = TextEditingController(text: old == null ? '30' : old.durationMinutes.toString());
  final notes = TextEditingController(text: old?.notes ?? '');
  final days = <int>{...(old?.days ?? [1, 2, 3, 4, 5, 6])};
  if (selectedBillingPlan == 'temporary') {
    days.add(7);
    if (selectedSundaySession == 'off') selectedSundaySession = selectedSession;
  }

  final knownPetNames = AppRepository.instance.petNameSuggestions(
    data,
    include: old?.petName ?? '',
  );
  const newPetValue = '__new_pet__';
  String selectedPet = old?.petName.trim().isNotEmpty == true
      ? old!.petName.trim()
      : newPetValue;

  const breedOptions = [
    'Labrador Retriever', 'Golden Retriever', 'German Shepherd',
    'Pomeranian', 'Beagle', 'Shih Tzu', 'Pug', 'Rottweiler',
    'Doberman', 'Indian Pariah / Indie', 'Husky', 'Boxer',
    'Cocker Spaniel', 'Dachshund', 'Other',
  ];
  String selectedBreed = breedOptions.contains(old?.breed)
      ? old!.breed
      : 'Other';

  const ageOptions = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25];
  const customAgeValue = -1;
  int selectedAge = ageOptions.contains(old?.age ?? 0)
      ? (old?.age ?? 0)
      : customAgeValue;

  const durationOptions = [15, 20, 30, 45, 60, 90];
  const customDurationValue = -1;
  int selectedDuration = durationOptions.contains(old?.durationMinutes ?? 30)
      ? (old?.durationMinutes ?? 30)
      : customDurationValue;

  Map<String, dynamic>? onboardingQuote;
  bool onboardingQuoteLoading = false;
  String? onboardingQuoteError;

  String? validate() {
    final customerIssue = CustomerBookingEngine.customerValidationIssue(
      name: name.text,
      phone: phone.text,
      flat: addressFlat.text,
      society: addressSociety.text,
      area: addressArea ?? '',
      city: addressCity.text,
      pin: addressPin.text,
      petNames: [
        selectedPet == newPetValue ? pet.text : selectedPet,
        ...extraPetNames.map((controller) => controller.text),
      ],
    );
    switch (customerIssue) {
      case 'customer_name_required':
        return hi ? 'ग्राहक का नाम भरें।' : 'Enter the customer name.';
      case 'customer_phone_invalid':
        return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
      case 'customer_address_incomplete':
        return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
      case 'customer_pin_invalid':
        return hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.';
      case 'customer_pet_name_required':
        return hi ? 'हर पेट का नाम भरें।' : 'Enter each pet name.';
    }
    if (selectedBillingPlan == 'temporary' &&
        existingCustomerBooking != null &&
        existingCustomerBooking!.billingPlan != 'temporary') {
      return hi
          ? 'इस ग्राहक की मौजूदा Monthly Booking को यहाँ Temporary में नहीं बदल सकते। Add Booking से नई Temporary Booking बनाएँ।'
          : 'This customer has an existing Monthly Booking. Create a new Temporary Booking from Add Booking instead of changing this booking.';
    }
    if (selectedBillingPlan == 'temporary' && existingCustomerBooking == null) {
      if (temporaryEndDate == null) {
        return hi ? 'टेम्पररी बुकिंग की अंतिम तारीख चुनें।' : 'Choose the temporary booking end date.';
      }
      if (temporaryEndDate!.isBefore(temporaryStartDate)) {
        return hi ? 'अंतिम तारीख, शुरू होने की तारीख के बाद रखें।' : 'End date must be on or after the start date.';
      }
    }
    final walkCount = selectedBillingPlan == 'temporary'
        ? temporaryWalkCount
        : selectedBillingPlan == 'monthly_triple' ? 3
        : selectedBillingPlan == 'monthly_quad' ? 4
        : selectedBillingPlan == 'monthly_both' ? 2
        : selectedBillingPlan == 'monthly_once' ? 1 : 0;
    if (walkCount >= 3) {
      final slots = <String>[time.text.trim(), eveningTime.text.trim(), thirdWalkTime.text.trim(), if (walkCount == 4) fourthWalkTime.text.trim()];
      bool validTime(String value) {
        final parts = value.split(':');
        if (parts.length != 2) return false;
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        return hour != null && hour >= 0 && hour <= 23 &&
            minute != null && minute >= 0 && minute <= 59;
      }
      if (slots.any((slot) => !validTime(slot)) ||
          slots.toSet().length != slots.length) {
        return hi
            ? 'हर वॉक का अलग और सही समय चुनें।'
            : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      if (selectedBillingPlan == 'temporary') {
        final quotedTotal = (onboardingQuote?['finalAmount'] as num?)?.toInt();
        if (quotedTotal == null) {
          return hi
              ? 'पहले प्रकाशित Temporary कीमत निकालें, फिर पेमेंट दर्ज करें।'
              : 'Calculate the published temporary price before entering payment.';
        }
        if (receivedAmount > quotedTotal ||
            (initialPaymentStatus == 'paid' && receivedAmount != quotedTotal) ||
            (initialPaymentStatus == 'advance' && receivedAmount >= quotedTotal)) {
          return initialPaymentStatus == 'paid'
              ? (hi ? 'Paid के लिए पूरी बिल राशि दर्ज करें।' : 'For Paid, enter the exact final bill amount.')
              : (hi ? 'Advance राशि अंतिम बिल से कम होनी चाहिए।' : 'Advance must be less than the final bill amount.');
        }
      }
      final expectedCharge = BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (old != null && expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final onboardingCustomerId = old?.id ??
      nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – Double Walk (सुबह + शाम)' : 'Monthly – Double Walk (Morning + Evening)')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – Single Walk' : 'Monthly – Single Walk')),
                DropdownMenuItem(value: 'monthly_triple', child: Text(hi ? 'मंथली – Triple Walk' : 'Monthly – Triple Walk')),
                DropdownMenuItem(value: 'monthly_quad', child: Text(hi ? 'मंथली – Quad Walk' : 'Monthly – Quad Walk')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – 1 से 4 वॉक प्रतिदिन' : 'Temporary – 1–4 walks per day')),
              ],
              onChanged: (value) => refresh(() {
                onboardingQuote = null;
                selectedBillingPlan = value ?? 'monthly_both';
                if (['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan)) { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') {
                  if (selectedSession == 'both' && temporaryWalkCount < 2) {
                    temporaryWalkCount = 2;
                  } else if (selectedSession != 'both') {
                    temporaryWalkCount = 1;
                  }
                  if (temporaryWalkCount >= 2) selectedSession = 'both';
                  fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = selectedSession;
                }
                if (initialPaymentStatus == 'paid') {
                  if (old == null) {
                    manualPaymentAmount = true;
                    initialPaidAmount.clear();
                  } else {
                    initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                  }
                } else if (initialPaymentStatus == 'advance') {
                  initialPaidAmount.clear();
                }
                error = null;
              }),
            ),
            if (selectedBillingPlan == 'temporary') ...[
              const SizedBox(height: 12),
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(hi ? 'टेम्पररी बुकिंग अवधि' : 'Temporary booking period',
                      style: Theme.of(context).textTheme.titleSmall),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(hi ? 'शुरू होने की तारीख' : 'Start date'),
                      subtitle: Text('${temporaryStartDate.day}/${temporaryStartDate.month}/${temporaryStartDate.year}'),
                      trailing: const Icon(Icons.calendar_month),
                      onTap: existingCustomerBooking == null ? () async {
                        final picked = await showDatePicker(
                          context: context, initialDate: temporaryStartDate,
                          firstDate: DateTime(2020), lastDate: DateTime(2100));
                        if (picked != null) refresh(() {
                          onboardingQuote = null;
                          temporaryStartDate = DateTime(picked.year, picked.month, picked.day);
                          if (temporaryEndDate != null && temporaryEndDate!.isBefore(temporaryStartDate)) {
                            temporaryEndDate = temporaryStartDate;
                          }
                          error = null;
                        });
                      } : null,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(hi ? 'अंतिम तारीख *' : 'End date *'),
                      subtitle: Text(temporaryEndDate == null
                        ? (hi ? 'तारीख चुनें' : 'Select end date')
                        : '${temporaryEndDate!.day}/${temporaryEndDate!.month}/${temporaryEndDate!.year}'),
                      trailing: const Icon(Icons.event),
                      onTap: existingCustomerBooking == null ? () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: temporaryEndDate ?? temporaryStartDate,
                          firstDate: temporaryStartDate, lastDate: DateTime(2100));
                        if (picked != null) refresh(() {
                          onboardingQuote = null;
                          temporaryEndDate = DateTime(picked.year, picked.month, picked.day);
                          error = null;
                        });
                      } : null,
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      value: temporaryWalkCount,
                      decoration: InputDecoration(
                        labelText: hi ? 'रोज़ कितनी वॉक' : 'Walks per day',
                        border: const OutlineInputBorder(),
                      ),
                      items: [1, 2, 3, 4].map((count) => DropdownMenuItem(
                        value: count,
                        child: Text('$count ${hi ? 'वॉक प्रतिदिन' : count == 1 ? 'walk per day' : 'walks per day'}'),
                      )).toList(),
                      onChanged: existingCustomerBooking == null ? (value) => refresh(() {
                        onboardingQuote = null;
                        temporaryWalkCount = value ?? 2;
                        selectedSession = temporaryWalkCount >= 2 ? 'both' : 'morning';
                        error = null;
                      }) : null,
                    ),
                    if (temporaryWalkCount == 1)
                      DropdownButtonFormField<String>(
                        value: selectedSession == 'evening' ? 'evening' : 'morning',
                        decoration: InputDecoration(labelText: hi ? 'वॉक का समय' : 'Walk session'),
                        items: [
                          DropdownMenuItem(value: 'morning', child: Text(hi ? 'सुबह' : 'Morning')),
                          DropdownMenuItem(value: 'evening', child: Text(hi ? 'शाम' : 'Evening')),
                        ],
                        onChanged: existingCustomerBooking == null ? (value) => refresh(() {
                          selectedSession = value ?? 'morning';
                          error = null;
                        }) : null,
                      ),
                    if (temporaryWalkCount >= 3) ...[
                      Text(hi ? 'हर वॉक का अलग समय (24 घंटे)' : 'Set each walk time (24-hour format)'),
                      _timePickerField(context, thirdWalkTime, hi ? 'तीसरी वॉक' : 'Third walk',
                        allowEmpty: false, onChanged: () => refresh(() => error = null)),
                      if (temporaryWalkCount == 4)
                        _timePickerField(context, fourthWalkTime, hi ? 'चौथी वॉक' : 'Fourth walk',
                          allowEmpty: false, onChanged: () => refresh(() => error = null)),
                    ],
                    Text(hi
                      ? 'रविवार बिल योग्य रहेंगे; अतिरिक्त छुट्टियाँ बिल बनाते समय अलग से घटेंगी।'
                      : 'Sundays remain billable; additional holidays are excluded when the bill is calculated.',
                      style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
            ],
            if (old == null) ...[
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(hi ? 'प्रकाशित कीमत का अनुमान' : 'Published price estimate',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    SizedBox(width: double.infinity, child: OutlinedButton.icon(
                      onPressed: onboardingQuoteLoading ? null : () async {
                        refresh(() { onboardingQuoteLoading = true; onboardingQuoteError = null; });
                        try {
                          final walks = selectedBillingPlan == 'temporary'
                              ? temporaryWalkCount
                              : selectedBillingPlan == 'monthly_once' ? 1
                              : selectedBillingPlan == 'monthly_both' ? 2
                              : selectedBillingPlan == 'monthly_triple' ? 3 : 4;
                          final start = selectedBillingPlan == 'temporary'
                              ? temporaryStartDate : BusinessTime.now();
                          final request = <String, dynamic>{
                            'customerId': onboardingCustomerId,
                            'bookingType': selectedBillingPlan == 'temporary' ? 'temporary' : 'monthly',
                            'walksPerDay': walks,
                            'walkDurationMinutes': int.tryParse(duration.text.trim()) ?? 30,
                            'billingPeriodStart': '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
                            'sundayAddonSelected': selectedBillingPlan != 'temporary' && selectedSundaySession != 'off',
                            if (selectedBillingPlan == 'temporary' && temporaryEndDate != null)
                              'billingPeriodEnd': '${temporaryEndDate!.year.toString().padLeft(4, '0')}-${temporaryEndDate!.month.toString().padLeft(2, '0')}-${temporaryEndDate!.day.toString().padLeft(2, '0')}',
                            if (onboardingCouponCode.text.trim().isNotEmpty)
                              'couponCode': onboardingCouponCode.text.trim().toUpperCase(),
                            if (selectedOnboardingDiscountId.isNotEmpty)
                              'discountConfigId': selectedOnboardingDiscountId,
                          };
                          final result = await AuthService.instance.postAuthenticatedJson(
                            '/v1/billing/quotes', request);
                          refresh(() {
                            onboardingQuote = Map<String, dynamic>.from(result);
                            onboardingQuoteLoading = false;
                          });
                        } catch (e) {
                          refresh(() {
                            onboardingQuote = null;
                            onboardingQuoteError = e.toString();
                            onboardingQuoteLoading = false;
                          });
                        }
                      },
                      icon: onboardingQuoteLoading
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.calculate_outlined),
                      label: Text(onboardingQuoteLoading
                          ? (hi ? 'गणना हो रही है…' : 'Calculating…')
                          : (hi ? 'प्रकाशित कीमत निकालें' : 'Calculate published price')),
                    )),
                    if (onboardingQuoteError != null) ...[
                      const SizedBox(height: 8),
                      Text(onboardingQuoteError!, style: const TextStyle(color: Colors.red)),
                    ],
                    if (onboardingQuote != null) ...[
                      const Divider(height: 20),
                      Text('${onboardingQuote!['planName'] ?? ''} • ${onboardingQuote!['walksPerDay']} ${hi ? 'वॉक/दिन' : 'walks/day'} • ${onboardingQuote!['duration']} min'),
                      if (onboardingQuote!['billableDays'] != null) ...[
                        Text('${hi ? 'प्रति दिन पैकेज' : 'Daily package'}: ₹${onboardingQuote!['unitPrice']}'),
                        Text('${hi ? 'बिल योग्य दिन' : 'Billable days'}: ${onboardingQuote!['billableDays']}'),
                        Text('${hi ? 'घटाई गई अतिरिक्त छुट्टियाँ' : 'Additional holidays excluded'}: ${(onboardingQuote!['holidayDates'] as List? ?? const []).length}'),
                      ],
                      Text('${hi ? 'प्लान कीमत' : 'Plan price'}: ₹${onboardingQuote!['originalAmount']}'),
                      if ((onboardingQuote!['sundayAddonAmount'] as num? ?? 0) > 0)
                        Text('${hi ? 'Sunday Add-on' : 'Sunday Add-on'}: ₹${onboardingQuote!['sundayAddonAmount']}'),
                      if ((onboardingQuote!['discountAmount'] as num? ?? 0) > 0)
                        Text('${hi ? 'छूट' : 'Discount'}: −₹${onboardingQuote!['discountAmount']}'),
                      const SizedBox(height: 4),
                      Text('${hi ? 'अनुमानित कुल' : 'Estimated total'}: ₹${onboardingQuote!['finalAmount']}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      Text(hi
                        ? 'यह Cloud की प्रकाशित pricing और छुट्टी नियमों से निकला अनुमान है। सेव करते समय बिल और छूट फिर से सत्यापित होंगे।'
                        : 'Calculated from Cloud-published pricing and holiday rules. The bill and discount are validated again when saved.',
                        style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ]),
                ),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  if (old == null) ...[
                    TextField(
                      controller: onboardingCouponCode,
                      onChanged: (value) {
                        refresh(() {
                          onboardingQuote = null;
                          if (value.trim().isNotEmpty && selectedOnboardingDiscountId.isNotEmpty) {
                            selectedOnboardingDiscountId = '';
                          }
                        });
                      },
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: hi ? 'कूपन कोड (वैकल्पिक)' : 'Coupon code (optional)',
                        helperText: hi ? 'कूपन की पात्रता और अंतिम छूट Cloud पर जाँची जाएगी। Discount चुना हो तो कूपन खाली रखें।' : 'Coupon eligibility and final discount are validated by Cloud. Leave blank when a discount is selected.',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Builder(builder: (context) {
                      final bookingType = selectedBillingPlan == 'temporary' ? 'temporary' : 'monthly';
                      final eligibleOptions = onboardingDiscounts.where((item) {
                        final config = Map<String, dynamic>.from(item['config'] as Map);
                        final types = config['bookingTypes'];
                        return types is! List || types.isEmpty || types.contains(bookingType);
                      }).toList();
                      if (!eligibleOptions.any((item) => item['id'] == selectedOnboardingDiscountId)) {
                        selectedOnboardingDiscountId = '';
                      }
                      String discountLabel(Map<String, dynamic> item) {
                        final config = Map<String, dynamic>.from(item['config'] as Map);
                        final type = config['discountType']?.toString();
                        final value = (config['discountValue'] as num?)?.toDouble() ?? 0;
                        final amount = type == 'percentage'
                            ? '${(value / 100).toStringAsFixed(value % 100 == 0 ? 0 : 2)}%'
                            : '₹${value.toStringAsFixed(0)}';
                        final name = config['name']?.toString().trim();
                        return '${name == null || name.isEmpty ? 'Discount' : name} • $amount';
                      }
                      return DropdownButtonFormField<String>(
                        value: selectedOnboardingDiscountId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: hi ? 'लागू Discount (वैकल्पिक)' : 'Apply discount (optional)',
                          helperText: eligibleOptions.isEmpty
                              ? (hi ? 'इस बुकिंग प्रकार के लिए कोई Active Discount उपलब्ध नहीं है।' : 'No active discount is available for this booking type.')
                              : (hi ? 'अंतिम पात्रता और छूट Cloud पर जाँची जाएगी। Coupon के साथ लागू नहीं होगा।' : 'Final eligibility and amount are checked by Cloud. Cannot be combined with a coupon.'),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          DropdownMenuItem(value: '', child: Text(hi ? 'कोई Discount नहीं' : 'No discount')),
                          ...eligibleOptions.map((item) => DropdownMenuItem(
                            value: item['id'].toString(),
                            child: Text(discountLabel(item), overflow: TextOverflow.ellipsis),
                          )),
                        ],
                        onChanged: (value) => refresh(() {
                          onboardingQuote = null;
                          selectedOnboardingDiscountId = value ?? '';
                          if (selectedOnboardingDiscountId.isNotEmpty) onboardingCouponCode.clear();
                          error = null;
                        }),
                      );
                    }),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (old == null) {
                        // New-customer prices come from the published Worker
                        // version, so never prefill a legacy hard-coded amount.
                        manualPaymentAmount = true;
                        initialPaidAmount.clear();
                      } else if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid' && old != null) ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (initialPaymentMethod == 'upi') ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: initialPaymentReference,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: hi ? 'UPI Reference (वैकल्पिक)' : 'UPI Reference (optional)',
                          helperText: hi
                              ? 'इसे खाली छोड़ सकते हैं। UPI payment सेव करने के लिए Reference ज़रूरी नहीं है।'
                              : 'You can leave this blank. A reference is not required to save a UPI payment.',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: ['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan) ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'दूसरी वॉक का समय *' : 'Second walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_triple' || selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, thirdWalkTime, hi ? 'तीसरी वॉक का समय *' : 'Third walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, fourthWalkTime, hi ? 'चौथी वॉक का समय *' : 'Fourth walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: selectedBillingPlan.startsWith('monthly_') ? null : (value) => refresh(() {
                onboardingQuote = null;
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextField(
                  controller: duration,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => refresh(() => onboardingQuote = null),
                  decoration: InputDecoration(
                    labelText: hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'अंतिम पैकेज कीमत प्रकाशित Pricing & Plans और बिल योग्य दिनों के अनुसार तय होगी।' : 'Final package pricing is calculated from published Pricing & Plans and billable days.'),
            if (selectedBillingPlan.startsWith('monthly_')) Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                onboardingQuote = null;
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  onboardingQuote = null;
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk times'}: ${selectedBillingPlan == 'monthly_triple' ? [time.text, eveningTime.text, thirdWalkTime.text].join(' / ') : selectedBillingPlan == 'monthly_quad' ? [time.text, eveningTime.text, thirdWalkTime.text, fourthWalkTime.text].join(' / ') : '${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}'}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(old == null ? (hi ? 'पुष्टि करें और बनाएँ' : 'Confirm & Create') : (hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save'))),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक और बुकिंग बनाएँ' : 'Create Customer & Booking') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = onboardingCustomerId;
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      customTimes: selectedBillingPlan == 'monthly_triple' || (selectedBillingPlan == 'temporary' && temporaryWalkCount == 3)
          ? [savedMorning, savedEvening, thirdWalkTime.text.trim()]
          : selectedBillingPlan == 'monthly_quad' || (selectedBillingPlan == 'temporary' && temporaryWalkCount == 4)
              ? [savedMorning, savedEvening, thirdWalkTime.text.trim(), fourthWalkTime.text.trim()]
              : const [],
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: selectedBillingPlan == 'temporary' ? temporaryStartDate : BusinessTime.now(),
              endDate: selectedBillingPlan == 'temporary' ? temporaryEndDate : null,
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final legacyPayment = old != null && received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      if (old == null) {
        if (initialBooking == null) {
          throw StateError('New customer onboarding requires its first booking.');
        }
        await AppRepository.instance.createCustomerOnboardingBundle(
          data,
          savedCustomer,
          booking: initialBooking,
          initialPaymentAmount: received,
          initialPaymentMethod: initialPaymentMethod,
          couponCode: onboardingCouponCode.text.trim(),
          discountConfigId: selectedOnboardingDiscountId,
          paymentReference: initialPaymentReference.text.trim(),
        );
      } else {
        await AppRepository.instance.saveCustomerBundle(
          data,
          savedCustomer,
          booking: initialBooking,
          payment: legacyPayment?.toJson(),
        );
      }
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'ग्राहक प्रोफाइल तैयार है!' : 'Customer Profile Created!'),
            content: Text(hi ? 'ग्राहक प्रोफाइल, शुरुआती बुकिंग और दर्ज किया गया पेमेंट सेव हो गया है।' : 'Customer profile, initial booking and any recorded payment have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'ग्राहक प्रोफाइल नहीं बन पाई' : 'Customer Creation Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, thirdWalkTime, fourthWalkTime, fee, duration, notes, initialPaidAmount,
    onboardingCouponCode, initialPaymentReference, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
);
      if (slots.any((slot) => !validSlot.hasMatch(slot)) || slots.toSet().length != slots.length) {
        return hi ? 'हर वॉक का अलग और सही समय चुनें।' : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk session'}: ${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
);
              if (slots.any((slot) => !validSlot.hasMatch(slot)) || slots.toSet().length != slots.length) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'हर वॉक का अलग और सही समय चुनें।' : 'Enter a valid, unique time for each walk.')));
                return;
              }
            }
            final paymentIssue = CustomerBookingEngine.rejoiningBookingPaymentIssue(
              paymentStatus: bookingPaymentStatus,
              received: received,
              fee: fee,
              temporary: temporary,
            );
            if (paymentIssue != null) {
              final message = paymentIssue == 'rejoining_paid_amount_mismatch'
                  ? (hi ? 'Paid के लिए पूरी फीस दर्ज करें।' : 'Enter the full plan fee for Paid.')
                  : (hi ? 'मिली हुई रकम दर्ज करें।' : 'Enter the amount received.');
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
              return;
            }
            setState(() => saving = true);
            final effectiveSession = once ? session : temporary ? c.walkSession : 'both';
            final booking = WalkBooking(
              id: nextNumericId(NumericIdCategory.booking, widget.data.bookings.map((item) => item.id)),
              customerId: c.id, billingPlan: plan, startDate: startDate, fee: fee,
              petId: selectedPet.id, petName: selectedPet.name,
              days: days,
              time: effectiveSession == 'evening' ? (c.eveningTime.isNotEmpty ? c.eveningTime : c.time) : c.time,
              eveningTime: effectiveSession == 'both' ? (c.eveningTime.isNotEmpty ? c.eveningTime : '18:00') : '',
              walkSession: effectiveSession,
              sundaySession: temporary ? (c.walkSession == 'evening' ? 'evening' : 'both') : sundayEnabled ? sundaySession : 'off',
              durationMinutes: once || plan == 'monthly_both' ? 30 : c.durationMinutes,
            );
            final payment = received > 0 ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []), title: c.name,
              amount: received, date: BusinessTime.now(), note: 'Booking payment',
              customerId: c.id, bookingId: booking.id,
              paymentMethod: bookingPaymentMethod,
              paymentStatus: bookingPaymentStatus == 'paid' ? 'paid' : 'advance',
            ) : null;
            try {
              await AppRepository.instance.saveBookingBundle(widget.data, booking, payment: payment?.toJson());
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? '${selectedPet.name} की नई Booking सेव हो गई।' : 'New booking for ${selectedPet.name} saved.')));
              Navigator.pop(context);
            } catch (error) {
              if (!mounted) return;
              setState(() => saving = false);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
            }
          },
          icon: const Icon(Icons.save),
          label: Text(hi ? 'नई Booking सेव करें' : 'Save new booking'),
        ),
      ]),
    );
  }
}

void openAddCustomerSearch(BuildContext context, AppData data) {
  Navigator.push(context, MaterialPageRoute(
    builder: (_) => AddCustomerSearchPage(data: data),
  ));
}

class AddCustomerSearchPage extends StatefulWidget {
  const AddCustomerSearchPage({super.key, required this.data});
  final AppData data;
  @override
  State<AddCustomerSearchPage> createState() => _AddCustomerSearchPageState();
}

class _AddCustomerSearchPageState extends State<AddCustomerSearchPage> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<WalkCustomer> get matches {
    final query = search.text.trim().toLowerCase();
    if (query.isEmpty) return [];
    return AppRepository.instance.customersMatchingQuery(
      widget.data, query: query,
    );
  }

  void _addNew() {
    final raw = search.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    _edit(context, widget.data, null,
      initialPhone: digits.length == 10 ? digits : '');
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final results = matches;
    final query = search.text.trim();
    final secondary = Theme.of(context).colorScheme.secondary;
    final onSecondary = Theme.of(context).colorScheme.onSecondary;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'ग्राहक जोड़ें' : 'Add Customer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: search,
          autofocus: true,
          cursorColor: secondary,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hi ? 'मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम खोजें' : 'Search mobile number, customer name or dog name',
            hintText: hi ? 'मोबाइल नंबर / ग्राहक का नाम / डॉग का नाम' : 'Mobile number / customer name / dog name',
            labelStyle: TextStyle(color: secondary),
            floatingLabelStyle: TextStyle(color: secondary),
            prefixIcon: Icon(Icons.search, color: secondary),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary.withOpacity(0.65)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (query.isEmpty)
          Text(hi ? 'ग्राहक का मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम लिखें।' : 'Enter a mobile number, customer name or dog name to find an existing customer.')
        else if (results.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(hi ? 'कोई पुराना ग्राहक नहीं मिला। नया ग्राहक जोड़ सकते हैं।' : 'No existing customer found. You can add a new customer.'),
          ))
        else ...[
          Text(hi ? 'मिले हुए ग्राहक' : 'Matching customers',
            style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ...results.map((customer) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.pets)),
            title: Text(customer.name.isEmpty ? customer.phone : customer.name),
            subtitle: Text('${customer.phone} • ${customer.customerPets.map((pet) => pet.name).join(', ')}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => RejoiningBookingPage(data: widget.data, customer: customer),
            )),
          ))),
        ],
        const SizedBox(height: 12),
        if (query.isNotEmpty)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: secondary,
              foregroundColor: onSecondary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _addNew,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(results.isEmpty
              ? (hi ? 'नया ग्राहक जोड़ें' : 'Add New Customer')
              : (hi ? 'इनमें से कोई नहीं – नया जोड़ें' : 'None of these – Add New')),
          )),
      ]),
    );
  }
}

Future<void> _edit(BuildContext context, AppData data, WalkCustomer? old, {String initialPhone = ''}) async {
  final hi = Localizations.localeOf(context).languageCode == 'hi';
  final name = TextEditingController(text: old?.name ?? '');
  final phone = TextEditingController(text: old?.phone ?? initialPhone);
  final addressFlat = TextEditingController(text: old?.addressFlat ?? '');
  final addressSociety = TextEditingController(text: old?.addressSociety ?? '');
  final addressCity = TextEditingController(text: old?.addressCity.isNotEmpty == true ? old!.addressCity : 'Greater Noida West');
  final addressPin = TextEditingController(text: old?.addressPin ?? '');
  String? addressArea = old?.addressArea.isNotEmpty == true ? old!.addressArea : null;
  final extraPetNames = <TextEditingController>[];
  final pet = TextEditingController(text: old?.petName ?? '');
  final breed = TextEditingController(text: old?.breed ?? '');
  final age = TextEditingController(text: old == null ? '' : old.age.toString());
  String selectedSession = old?.walkSession ?? 'both';
  String selectedBillingPlan = ['monthly_once', 'monthly_triple', 'monthly_quad', 'temporary'].contains(old?.billingPlan) ? old!.billingPlan : 'monthly_both';
  String initialPaymentStatus = 'pay_later';
  String initialPaymentMethod = 'cash';
  bool manualPaymentAmount = false;
  final initialPaidAmount = TextEditingController();
  String selectedSundaySession = old?.sundaySession ?? (old?.billingPlan == 'temporary' ? 'both' : 'off');
  final time = TextEditingController(text: old?.time ?? '07:00');
  // Evening-only customers store their selected evening clock in the time field.
  // Restore it into the visible evening picker when editing.
  final eveningTime = TextEditingController(
    text: old == null
        ? '18:00'
        : selectedSession == 'evening'
            ? old.time
            : (old.eveningTime.trim().isNotEmpty ? old.eveningTime : '18:00'),
  );
  final thirdWalkTime = TextEditingController(text: old?.customTimes.length == 3 ? old!.customTimes[2] : '13:00');
  final fourthWalkTime = TextEditingController(text: old?.customTimes.length == 4 ? old!.customTimes[3] : '19:00');
  final fee = TextEditingController(
    text: old == null
        ? BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString()
        : old.fee.toString(),
  );
  final duration = TextEditingController(text: old == null ? '30' : old.durationMinutes.toString());
  final notes = TextEditingController(text: old?.notes ?? '');
  final days = <int>{...(old?.days ?? [1, 2, 3, 4, 5, 6])};
  if (selectedBillingPlan == 'temporary') {
    days.add(7);
    if (selectedSundaySession == 'off') selectedSundaySession = selectedSession;
  }

  final knownPetNames = AppRepository.instance.petNameSuggestions(
    data,
    include: old?.petName ?? '',
  );
  const newPetValue = '__new_pet__';
  String selectedPet = old?.petName.trim().isNotEmpty == true
      ? old!.petName.trim()
      : newPetValue;

  const breedOptions = [
    'Labrador Retriever', 'Golden Retriever', 'German Shepherd',
    'Pomeranian', 'Beagle', 'Shih Tzu', 'Pug', 'Rottweiler',
    'Doberman', 'Indian Pariah / Indie', 'Husky', 'Boxer',
    'Cocker Spaniel', 'Dachshund', 'Other',
  ];
  String selectedBreed = breedOptions.contains(old?.breed)
      ? old!.breed
      : 'Other';

  const ageOptions = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25];
  const customAgeValue = -1;
  int selectedAge = ageOptions.contains(old?.age ?? 0)
      ? (old?.age ?? 0)
      : customAgeValue;

  const durationOptions = [15, 20, 30, 45, 60, 90];
  const customDurationValue = -1;
  int selectedDuration = durationOptions.contains(old?.durationMinutes ?? 30)
      ? (old?.durationMinutes ?? 30)
      : customDurationValue;

  String? validate() {
    final customerIssue = CustomerBookingEngine.customerValidationIssue(
      name: name.text,
      phone: phone.text,
      flat: addressFlat.text,
      society: addressSociety.text,
      area: addressArea ?? '',
      city: addressCity.text,
      pin: addressPin.text,
      petNames: [
        selectedPet == newPetValue ? pet.text : selectedPet,
        ...extraPetNames.map((controller) => controller.text),
      ],
    );
    switch (customerIssue) {
      case 'customer_name_required':
        return hi ? 'ग्राहक का नाम भरें।' : 'Enter the customer name.';
      case 'customer_phone_invalid':
        return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
      case 'customer_address_incomplete':
        return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
      case 'customer_pin_invalid':
        return hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.';
      case 'customer_pet_name_required':
        return hi ? 'हर पेट का नाम भरें।' : 'Enter each pet name.';
    }
    final walkCount = selectedBillingPlan == 'monthly_triple' ? 3 : selectedBillingPlan == 'monthly_quad' ? 4 : selectedBillingPlan == 'monthly_both' ? 2 : selectedBillingPlan == 'monthly_once' ? 1 : 0;
    if (walkCount >= 3) {
      final slots = <String>[time.text.trim(), eveningTime.text.trim(), thirdWalkTime.text.trim(), if (walkCount == 4) fourthWalkTime.text.trim()];
      bool validTime(String value) {
        final parts = value.split(':');
        if (parts.length != 2) return false;
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        return hour != null && hour >= 0 && hour <= 23 &&
            minute != null && minute >= 0 && minute <= 59;
      }
      if (slots.any((slot) => !validTime(slot)) ||
          slots.toSet().length != slots.length) {
        return hi
            ? 'हर वॉक का अलग और सही समय चुनें।'
            : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – 1 वॉक ₹1,999' : 'Monthly – Single Walk ₹1,999')),
                DropdownMenuItem(value: 'monthly_triple', child: Text(hi ? 'मंथली – 3 वॉक ₹3,999' : 'Monthly – Triple Walk ₹3,999')),
                DropdownMenuItem(value: 'monthly_quad', child: Text(hi ? 'मंथली – 4 वॉक ₹4,999' : 'Monthly – Quad Walk ₹4,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan)) { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: ['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan) ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'दूसरी वॉक का समय *' : 'Second walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_triple' || selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, thirdWalkTime, hi ? 'तीसरी वॉक का समय *' : 'Third walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, fourthWalkTime, hi ? 'चौथी वॉक का समय *' : 'Fourth walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: selectedBillingPlan.startsWith('monthly_') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan.startsWith('monthly_')) Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk times'}: ${selectedBillingPlan == 'monthly_triple' ? [time.text, eveningTime.text, thirdWalkTime.text].join(' / ') : selectedBillingPlan == 'monthly_quad' ? [time.text, eveningTime.text, thirdWalkTime.text, fourthWalkTime.text].join(' / ') : '${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}'}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      customTimes: selectedBillingPlan == 'monthly_triple' ? [savedMorning, savedEvening, thirdWalkTime.text.trim()] : selectedBillingPlan == 'monthly_quad' ? [savedMorning, savedEvening, thirdWalkTime.text.trim(), fourthWalkTime.text.trim()] : const [],
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
);
      if (slots.any((slot) => !validSlot.hasMatch(slot)) || slots.toSet().length != slots.length) {
        return hi ? 'हर वॉक का अलग और सही समय चुनें।' : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk session'}: ${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
,
              );
              if (slots.any((slot) => !validSlot.hasMatch(slot)) ||
                  slots.toSet().length != slots.length) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(hi
                      ? 'हर वॉक के लिए सही और अलग समय दर्ज करें।'
                      : 'Enter a valid, unique time for every walk.'),
                ));
                return;
              }
            }
            final paymentIssue =
                CustomerBookingEngine.rejoiningBookingPaymentIssue(
              paymentStatus: bookingPaymentStatus,
              received: received,
              fee: fee,
              temporary: temporary,
            );
            if (paymentIssue != null) {
              final message = paymentIssue == 'rejoining_paid_amount_mismatch'
                  ? (hi ? 'Paid के लिए पूरी फीस दर्ज करें।' : 'Enter the full plan fee for Paid.')
                  : (hi ? 'मिली हुई रकम दर्ज करें।' : 'Enter the amount received.');
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
              return;
            }
            setState(() => saving = true);
            final effectiveSession = once ? session : temporary ? c.walkSession : 'both';
            final configuredTimes = triple || quad ? <String>[c.time, c.eveningTime.isNotEmpty ? c.eveningTime : '18:00', thirdWalkTime.text.trim(), if (quad) fourthWalkTime.text.trim()] : const <String>[];
            final booking = WalkBooking(
              id: nextNumericId(NumericIdCategory.booking, widget.data.bookings.map((item) => item.id)),
              customerId: c.id, billingPlan: plan, startDate: startDate, fee: fee,
              petId: selectedPet.id, petName: selectedPet.name,
              days: days,
              time: effectiveSession == 'evening' ? (c.eveningTime.isNotEmpty ? c.eveningTime : c.time) : c.time,
              eveningTime: effectiveSession == 'both' ? (c.eveningTime.isNotEmpty ? c.eveningTime : '18:00') : '',
              walkSession: effectiveSession,
              sundaySession: temporary ? (c.walkSession == 'evening' ? 'evening' : 'both') : sundayEnabled ? sundaySession : 'off',
              durationMinutes: !temporary ? 30 : c.durationMinutes,
              customTimes: configuredTimes,
            );
            final payment = received > 0 ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []), title: c.name,
              amount: received, date: BusinessTime.now(), note: 'Booking payment',
              customerId: c.id, bookingId: booking.id,
              paymentMethod: bookingPaymentMethod,
              paymentStatus: bookingPaymentStatus == 'paid' ? 'paid' : 'advance',
            ) : null;
            try {
              await AppRepository.instance.saveBookingBundle(widget.data, booking, payment: payment?.toJson());
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? '${selectedPet.name} की नई Booking सेव हो गई।' : 'New booking for ${selectedPet.name} saved.')));
              Navigator.pop(context);
            } catch (error) {
              if (!mounted) return;
              setState(() => saving = false);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
            }
          },
          icon: const Icon(Icons.save),
          label: Text(hi ? 'नई Booking सेव करें' : 'Save new booking'),
        ),
      ]),
    );
  }
}

void openAddCustomerSearch(BuildContext context, AppData data) {
  Navigator.push(context, MaterialPageRoute(
    builder: (_) => AddCustomerSearchPage(data: data),
  ));
}

class AddCustomerSearchPage extends StatefulWidget {
  const AddCustomerSearchPage({super.key, required this.data});
  final AppData data;
  @override
  State<AddCustomerSearchPage> createState() => _AddCustomerSearchPageState();
}

class _AddCustomerSearchPageState extends State<AddCustomerSearchPage> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<WalkCustomer> get matches {
    final query = search.text.trim().toLowerCase();
    if (query.isEmpty) return [];
    return AppRepository.instance.customersMatchingQuery(
      widget.data, query: query,
    );
  }

  void _addNew() {
    final raw = search.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    _edit(context, widget.data, null,
      initialPhone: digits.length == 10 ? digits : '');
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final results = matches;
    final query = search.text.trim();
    final secondary = Theme.of(context).colorScheme.secondary;
    final onSecondary = Theme.of(context).colorScheme.onSecondary;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'ग्राहक जोड़ें' : 'Add Customer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: search,
          autofocus: true,
          cursorColor: secondary,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hi ? 'मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम खोजें' : 'Search mobile number, customer name or dog name',
            hintText: hi ? 'मोबाइल नंबर / ग्राहक का नाम / डॉग का नाम' : 'Mobile number / customer name / dog name',
            labelStyle: TextStyle(color: secondary),
            floatingLabelStyle: TextStyle(color: secondary),
            prefixIcon: Icon(Icons.search, color: secondary),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary.withOpacity(0.65)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (query.isEmpty)
          Text(hi ? 'ग्राहक का मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम लिखें।' : 'Enter a mobile number, customer name or dog name to find an existing customer.')
        else if (results.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(hi ? 'कोई पुराना ग्राहक नहीं मिला। नया ग्राहक जोड़ सकते हैं।' : 'No existing customer found. You can add a new customer.'),
          ))
        else ...[
          Text(hi ? 'मिले हुए ग्राहक' : 'Matching customers',
            style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ...results.map((customer) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.pets)),
            title: Text(customer.name.isEmpty ? customer.phone : customer.name),
            subtitle: Text('${customer.phone} • ${customer.customerPets.map((pet) => pet.name).join(', ')}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => RejoiningBookingPage(data: widget.data, customer: customer),
            )),
          ))),
        ],
        const SizedBox(height: 12),
        if (query.isNotEmpty)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: secondary,
              foregroundColor: onSecondary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _addNew,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(results.isEmpty
              ? (hi ? 'नया ग्राहक जोड़ें' : 'Add New Customer')
              : (hi ? 'इनमें से कोई नहीं – नया जोड़ें' : 'None of these – Add New')),
          )),
      ]),
    );
  }
}

Future<void> _edit(BuildContext context, AppData data, WalkCustomer? old, {String initialPhone = ''}) async {
  final hi = Localizations.localeOf(context).languageCode == 'hi';
  final name = TextEditingController(text: old?.name ?? '');
  final phone = TextEditingController(text: old?.phone ?? initialPhone);
  final addressFlat = TextEditingController(text: old?.addressFlat ?? '');
  final addressSociety = TextEditingController(text: old?.addressSociety ?? '');
  final addressCity = TextEditingController(text: old?.addressCity.isNotEmpty == true ? old!.addressCity : 'Greater Noida West');
  final addressPin = TextEditingController(text: old?.addressPin ?? '');
  String? addressArea = old?.addressArea.isNotEmpty == true ? old!.addressArea : null;
  final extraPetNames = <TextEditingController>[];
  final pet = TextEditingController(text: old?.petName ?? '');
  final breed = TextEditingController(text: old?.breed ?? '');
  final age = TextEditingController(text: old == null ? '' : old.age.toString());
  String selectedSession = old?.walkSession ?? 'both';
  String selectedBillingPlan = ['monthly_once', 'monthly_triple', 'monthly_quad', 'temporary'].contains(old?.billingPlan) ? old!.billingPlan : 'monthly_both';
  String initialPaymentStatus = 'pay_later';
  String initialPaymentMethod = 'cash';
  bool manualPaymentAmount = false;
  final initialPaidAmount = TextEditingController();
  String selectedSundaySession = old?.sundaySession ?? (old?.billingPlan == 'temporary' ? 'both' : 'off');
  final time = TextEditingController(text: old?.time ?? '07:00');
  // Evening-only customers store their selected evening clock in the time field.
  // Restore it into the visible evening picker when editing.
  final eveningTime = TextEditingController(
    text: old == null
        ? '18:00'
        : selectedSession == 'evening'
            ? old.time
            : (old.eveningTime.trim().isNotEmpty ? old.eveningTime : '18:00'),
  );
  final thirdWalkTime = TextEditingController(text: old?.customTimes.length == 3 ? old!.customTimes[2] : '13:00');
  final fourthWalkTime = TextEditingController(text: old?.customTimes.length == 4 ? old!.customTimes[3] : '19:00');
  final fee = TextEditingController(
    text: old == null
        ? BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString()
        : old.fee.toString(),
  );
  final duration = TextEditingController(text: old == null ? '30' : old.durationMinutes.toString());
  final notes = TextEditingController(text: old?.notes ?? '');
  final days = <int>{...(old?.days ?? [1, 2, 3, 4, 5, 6])};
  if (selectedBillingPlan == 'temporary') {
    days.add(7);
    if (selectedSundaySession == 'off') selectedSundaySession = selectedSession;
  }

  final knownPetNames = AppRepository.instance.petNameSuggestions(
    data,
    include: old?.petName ?? '',
  );
  const newPetValue = '__new_pet__';
  String selectedPet = old?.petName.trim().isNotEmpty == true
      ? old!.petName.trim()
      : newPetValue;

  const breedOptions = [
    'Labrador Retriever', 'Golden Retriever', 'German Shepherd',
    'Pomeranian', 'Beagle', 'Shih Tzu', 'Pug', 'Rottweiler',
    'Doberman', 'Indian Pariah / Indie', 'Husky', 'Boxer',
    'Cocker Spaniel', 'Dachshund', 'Other',
  ];
  String selectedBreed = breedOptions.contains(old?.breed)
      ? old!.breed
      : 'Other';

  const ageOptions = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25];
  const customAgeValue = -1;
  int selectedAge = ageOptions.contains(old?.age ?? 0)
      ? (old?.age ?? 0)
      : customAgeValue;

  const durationOptions = [15, 20, 30, 45, 60, 90];
  const customDurationValue = -1;
  int selectedDuration = durationOptions.contains(old?.durationMinutes ?? 30)
      ? (old?.durationMinutes ?? 30)
      : customDurationValue;

  String? validate() {
    final customerIssue = CustomerBookingEngine.customerValidationIssue(
      name: name.text,
      phone: phone.text,
      flat: addressFlat.text,
      society: addressSociety.text,
      area: addressArea ?? '',
      city: addressCity.text,
      pin: addressPin.text,
      petNames: [
        selectedPet == newPetValue ? pet.text : selectedPet,
        ...extraPetNames.map((controller) => controller.text),
      ],
    );
    switch (customerIssue) {
      case 'customer_name_required':
        return hi ? 'ग्राहक का नाम भरें।' : 'Enter the customer name.';
      case 'customer_phone_invalid':
        return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
      case 'customer_address_incomplete':
        return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
      case 'customer_pin_invalid':
        return hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.';
      case 'customer_pet_name_required':
        return hi ? 'हर पेट का नाम भरें।' : 'Enter each pet name.';
    }
    final walkCount = selectedBillingPlan == 'monthly_triple' ? 3 : selectedBillingPlan == 'monthly_quad' ? 4 : selectedBillingPlan == 'monthly_both' ? 2 : selectedBillingPlan == 'monthly_once' ? 1 : 0;
    if (walkCount >= 3) {
      final slots = <String>[time.text.trim(), eveningTime.text.trim(), thirdWalkTime.text.trim(), if (walkCount == 4) fourthWalkTime.text.trim()];
      bool validTime(String value) {
        final parts = value.split(':');
        if (parts.length != 2) return false;
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        return hour != null && hour >= 0 && hour <= 23 &&
            minute != null && minute >= 0 && minute <= 59;
      }
      if (slots.any((slot) => !validTime(slot)) ||
          slots.toSet().length != slots.length) {
        return hi
            ? 'हर वॉक का अलग और सही समय चुनें।'
            : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – 1 वॉक ₹1,999' : 'Monthly – Single Walk ₹1,999')),
                DropdownMenuItem(value: 'monthly_triple', child: Text(hi ? 'मंथली – 3 वॉक ₹3,999' : 'Monthly – Triple Walk ₹3,999')),
                DropdownMenuItem(value: 'monthly_quad', child: Text(hi ? 'मंथली – 4 वॉक ₹4,999' : 'Monthly – Quad Walk ₹4,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan)) { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: ['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan) ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'दूसरी वॉक का समय *' : 'Second walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_triple' || selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, thirdWalkTime, hi ? 'तीसरी वॉक का समय *' : 'Third walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, fourthWalkTime, hi ? 'चौथी वॉक का समय *' : 'Fourth walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: selectedBillingPlan.startsWith('monthly_') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan.startsWith('monthly_')) Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk times'}: ${selectedBillingPlan == 'monthly_triple' ? [time.text, eveningTime.text, thirdWalkTime.text].join(' / ') : selectedBillingPlan == 'monthly_quad' ? [time.text, eveningTime.text, thirdWalkTime.text, fourthWalkTime.text].join(' / ') : '${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}'}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      customTimes: selectedBillingPlan == 'monthly_triple' ? [savedMorning, savedEvening, thirdWalkTime.text.trim()] : selectedBillingPlan == 'monthly_quad' ? [savedMorning, savedEvening, thirdWalkTime.text.trim(), fourthWalkTime.text.trim()] : const [],
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
);
      if (slots.any((slot) => !validSlot.hasMatch(slot)) || slots.toSet().length != slots.length) {
        return hi ? 'हर वॉक का अलग और सही समय चुनें।' : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk session'}: ${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
);
              if (slots.any((slot) => !validSlot.hasMatch(slot)) || slots.toSet().length != slots.length) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'हर वॉक का अलग और सही समय चुनें।' : 'Enter a valid, unique time for each walk.')));
                return;
              }
            }
            final paymentIssue = CustomerBookingEngine.rejoiningBookingPaymentIssue(
              paymentStatus: bookingPaymentStatus,
              received: received,
              fee: fee,
              temporary: temporary,
            );
            if (paymentIssue != null) {
              final message = paymentIssue == 'rejoining_paid_amount_mismatch'
                  ? (hi ? 'Paid के लिए पूरी फीस दर्ज करें।' : 'Enter the full plan fee for Paid.')
                  : (hi ? 'मिली हुई रकम दर्ज करें।' : 'Enter the amount received.');
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
              return;
            }
            setState(() => saving = true);
            final effectiveSession = once ? session : temporary ? c.walkSession : 'both';
            final booking = WalkBooking(
              id: nextNumericId(NumericIdCategory.booking, widget.data.bookings.map((item) => item.id)),
              customerId: c.id, billingPlan: plan, startDate: startDate, fee: fee,
              petId: selectedPet.id, petName: selectedPet.name,
              days: days,
              time: effectiveSession == 'evening' ? (c.eveningTime.isNotEmpty ? c.eveningTime : c.time) : c.time,
              eveningTime: effectiveSession == 'both' ? (c.eveningTime.isNotEmpty ? c.eveningTime : '18:00') : '',
              walkSession: effectiveSession,
              sundaySession: temporary ? (c.walkSession == 'evening' ? 'evening' : 'both') : sundayEnabled ? sundaySession : 'off',
              durationMinutes: once || plan == 'monthly_both' ? 30 : c.durationMinutes,
            );
            final payment = received > 0 ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []), title: c.name,
              amount: received, date: BusinessTime.now(), note: 'Booking payment',
              customerId: c.id, bookingId: booking.id,
              paymentMethod: bookingPaymentMethod,
              paymentStatus: bookingPaymentStatus == 'paid' ? 'paid' : 'advance',
            ) : null;
            try {
              await AppRepository.instance.saveBookingBundle(widget.data, booking, payment: payment?.toJson());
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? '${selectedPet.name} की नई Booking सेव हो गई।' : 'New booking for ${selectedPet.name} saved.')));
              Navigator.pop(context);
            } catch (error) {
              if (!mounted) return;
              setState(() => saving = false);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
            }
          },
          icon: const Icon(Icons.save),
          label: Text(hi ? 'नई Booking सेव करें' : 'Save new booking'),
        ),
      ]),
    );
  }
}

void openAddCustomerSearch(BuildContext context, AppData data) {
  Navigator.push(context, MaterialPageRoute(
    builder: (_) => AddCustomerSearchPage(data: data),
  ));
}

class AddCustomerSearchPage extends StatefulWidget {
  const AddCustomerSearchPage({super.key, required this.data});
  final AppData data;
  @override
  State<AddCustomerSearchPage> createState() => _AddCustomerSearchPageState();
}

class _AddCustomerSearchPageState extends State<AddCustomerSearchPage> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<WalkCustomer> get matches {
    final query = search.text.trim().toLowerCase();
    if (query.isEmpty) return [];
    return AppRepository.instance.customersMatchingQuery(
      widget.data, query: query,
    );
  }

  void _addNew() {
    final raw = search.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    _edit(context, widget.data, null,
      initialPhone: digits.length == 10 ? digits : '');
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final results = matches;
    final query = search.text.trim();
    final secondary = Theme.of(context).colorScheme.secondary;
    final onSecondary = Theme.of(context).colorScheme.onSecondary;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'ग्राहक जोड़ें' : 'Add Customer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: search,
          autofocus: true,
          cursorColor: secondary,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hi ? 'मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम खोजें' : 'Search mobile number, customer name or dog name',
            hintText: hi ? 'मोबाइल नंबर / ग्राहक का नाम / डॉग का नाम' : 'Mobile number / customer name / dog name',
            labelStyle: TextStyle(color: secondary),
            floatingLabelStyle: TextStyle(color: secondary),
            prefixIcon: Icon(Icons.search, color: secondary),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary.withOpacity(0.65)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: secondary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (query.isEmpty)
          Text(hi ? 'ग्राहक का मोबाइल नंबर, ग्राहक का नाम या डॉग का नाम लिखें।' : 'Enter a mobile number, customer name or dog name to find an existing customer.')
        else if (results.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(hi ? 'कोई पुराना ग्राहक नहीं मिला। नया ग्राहक जोड़ सकते हैं।' : 'No existing customer found. You can add a new customer.'),
          ))
        else ...[
          Text(hi ? 'मिले हुए ग्राहक' : 'Matching customers',
            style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ...results.map((customer) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.pets)),
            title: Text(customer.name.isEmpty ? customer.phone : customer.name),
            subtitle: Text('${customer.phone} • ${customer.customerPets.map((pet) => pet.name).join(', ')}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => RejoiningBookingPage(data: widget.data, customer: customer),
            )),
          ))),
        ],
        const SizedBox(height: 12),
        if (query.isNotEmpty)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: secondary,
              foregroundColor: onSecondary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _addNew,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(results.isEmpty
              ? (hi ? 'नया ग्राहक जोड़ें' : 'Add New Customer')
              : (hi ? 'इनमें से कोई नहीं – नया जोड़ें' : 'None of these – Add New')),
          )),
      ]),
    );
  }
}

Future<void> _edit(BuildContext context, AppData data, WalkCustomer? old, {String initialPhone = ''}) async {
  final hi = Localizations.localeOf(context).languageCode == 'hi';
  final name = TextEditingController(text: old?.name ?? '');
  final phone = TextEditingController(text: old?.phone ?? initialPhone);
  final addressFlat = TextEditingController(text: old?.addressFlat ?? '');
  final addressSociety = TextEditingController(text: old?.addressSociety ?? '');
  final addressCity = TextEditingController(text: old?.addressCity.isNotEmpty == true ? old!.addressCity : 'Greater Noida West');
  final addressPin = TextEditingController(text: old?.addressPin ?? '');
  String? addressArea = old?.addressArea.isNotEmpty == true ? old!.addressArea : null;
  final extraPetNames = <TextEditingController>[];
  final pet = TextEditingController(text: old?.petName ?? '');
  final breed = TextEditingController(text: old?.breed ?? '');
  final age = TextEditingController(text: old == null ? '' : old.age.toString());
  String selectedSession = old?.walkSession ?? 'both';
  String selectedBillingPlan = ['monthly_once', 'monthly_triple', 'monthly_quad', 'temporary'].contains(old?.billingPlan) ? old!.billingPlan : 'monthly_both';
  String initialPaymentStatus = 'pay_later';
  String initialPaymentMethod = 'cash';
  bool manualPaymentAmount = false;
  final initialPaidAmount = TextEditingController();
  String selectedSundaySession = old?.sundaySession ?? (old?.billingPlan == 'temporary' ? 'both' : 'off');
  final time = TextEditingController(text: old?.time ?? '07:00');
  // Evening-only customers store their selected evening clock in the time field.
  // Restore it into the visible evening picker when editing.
  final eveningTime = TextEditingController(
    text: old == null
        ? '18:00'
        : selectedSession == 'evening'
            ? old.time
            : (old.eveningTime.trim().isNotEmpty ? old.eveningTime : '18:00'),
  );
  final thirdWalkTime = TextEditingController(text: old?.customTimes.length == 3 ? old!.customTimes[2] : '13:00');
  final fourthWalkTime = TextEditingController(text: old?.customTimes.length == 4 ? old!.customTimes[3] : '19:00');
  final fee = TextEditingController(
    text: old == null
        ? BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString()
        : old.fee.toString(),
  );
  final duration = TextEditingController(text: old == null ? '30' : old.durationMinutes.toString());
  final notes = TextEditingController(text: old?.notes ?? '');
  final days = <int>{...(old?.days ?? [1, 2, 3, 4, 5, 6])};
  if (selectedBillingPlan == 'temporary') {
    days.add(7);
    if (selectedSundaySession == 'off') selectedSundaySession = selectedSession;
  }

  final knownPetNames = AppRepository.instance.petNameSuggestions(
    data,
    include: old?.petName ?? '',
  );
  const newPetValue = '__new_pet__';
  String selectedPet = old?.petName.trim().isNotEmpty == true
      ? old!.petName.trim()
      : newPetValue;

  const breedOptions = [
    'Labrador Retriever', 'Golden Retriever', 'German Shepherd',
    'Pomeranian', 'Beagle', 'Shih Tzu', 'Pug', 'Rottweiler',
    'Doberman', 'Indian Pariah / Indie', 'Husky', 'Boxer',
    'Cocker Spaniel', 'Dachshund', 'Other',
  ];
  String selectedBreed = breedOptions.contains(old?.breed)
      ? old!.breed
      : 'Other';

  const ageOptions = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25];
  const customAgeValue = -1;
  int selectedAge = ageOptions.contains(old?.age ?? 0)
      ? (old?.age ?? 0)
      : customAgeValue;

  const durationOptions = [15, 20, 30, 45, 60, 90];
  const customDurationValue = -1;
  int selectedDuration = durationOptions.contains(old?.durationMinutes ?? 30)
      ? (old?.durationMinutes ?? 30)
      : customDurationValue;

  String? validate() {
    final customerIssue = CustomerBookingEngine.customerValidationIssue(
      name: name.text,
      phone: phone.text,
      flat: addressFlat.text,
      society: addressSociety.text,
      area: addressArea ?? '',
      city: addressCity.text,
      pin: addressPin.text,
      petNames: [
        selectedPet == newPetValue ? pet.text : selectedPet,
        ...extraPetNames.map((controller) => controller.text),
      ],
    );
    switch (customerIssue) {
      case 'customer_name_required':
        return hi ? 'ग्राहक का नाम भरें।' : 'Enter the customer name.';
      case 'customer_phone_invalid':
        return hi ? '10 अंकों का मोबाइल नंबर भरें।' : 'Enter a valid 10-digit mobile number.';
      case 'customer_address_incomplete':
        return hi ? 'फ्लैट नंबर, सोसाइटी और शहर भरें।' : 'Enter flat number, society and city.';
      case 'customer_pin_invalid':
        return hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.';
      case 'customer_pet_name_required':
        return hi ? 'हर पेट का नाम भरें।' : 'Enter each pet name.';
    }
    final walkCount = selectedBillingPlan == 'monthly_triple' ? 3 : selectedBillingPlan == 'monthly_quad' ? 4 : selectedBillingPlan == 'monthly_both' ? 2 : selectedBillingPlan == 'monthly_once' ? 1 : 0;
    if (walkCount >= 3) {
      final slots = <String>[time.text.trim(), eveningTime.text.trim(), thirdWalkTime.text.trim(), if (walkCount == 4) fourthWalkTime.text.trim()];
      bool validTime(String value) {
        final parts = value.split(':');
        if (parts.length != 2) return false;
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        return hour != null && hour >= 0 && hour <= 23 &&
            minute != null && minute >= 0 && minute <= 59;
      }
      if (slots.any((slot) => !validTime(slot)) ||
          slots.toSet().length != slots.length) {
        return hi
            ? 'हर वॉक का अलग और सही समय चुनें।'
            : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – 1 वॉक ₹1,999' : 'Monthly – Single Walk ₹1,999')),
                DropdownMenuItem(value: 'monthly_triple', child: Text(hi ? 'मंथली – 3 वॉक ₹3,999' : 'Monthly – Triple Walk ₹3,999')),
                DropdownMenuItem(value: 'monthly_quad', child: Text(hi ? 'मंथली – 4 वॉक ₹4,999' : 'Monthly – Quad Walk ₹4,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan)) { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: ['monthly_both', 'monthly_triple', 'monthly_quad'].contains(selectedBillingPlan) ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'दूसरी वॉक का समय *' : 'Second walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_triple' || selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, thirdWalkTime, hi ? 'तीसरी वॉक का समय *' : 'Third walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedBillingPlan == 'monthly_quad')
              _timePickerField(context, fourthWalkTime, hi ? 'चौथी वॉक का समय *' : 'Fourth walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: selectedBillingPlan.startsWith('monthly_') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan.startsWith('monthly_')) Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk times'}: ${selectedBillingPlan == 'monthly_triple' ? [time.text, eveningTime.text, thirdWalkTime.text].join(' / ') : selectedBillingPlan == 'monthly_quad' ? [time.text, eveningTime.text, thirdWalkTime.text, fourthWalkTime.text].join(' / ') : '${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}'}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      customTimes: selectedBillingPlan == 'monthly_triple' ? [savedMorning, savedEvening, thirdWalkTime.text.trim()] : selectedBillingPlan == 'monthly_quad' ? [savedMorning, savedEvening, thirdWalkTime.text.trim(), fourthWalkTime.text.trim()] : const [],
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
);
      if (slots.any((slot) => !validSlot.hasMatch(slot)) || slots.toSet().length != slots.length) {
        return hi ? 'हर वॉक का अलग और सही समय चुनें।' : 'Choose a valid, unique time for every walk.';
      }
    }
    if (selectedBreed == 'Other' && breed.text.trim().isEmpty) {
      return hi ? 'कुत्ते की नस्ल भरें।' : 'Enter the dog breed.';
    }
    if (initialPaymentStatus != 'pay_later') {
      final receivedAmount = int.tryParse(initialPaidAmount.text.trim());
      if (receivedAmount == null || receivedAmount <= 0) {
        return hi ? 'मिली हुई रकम सही दर्ज करें।' : 'Enter a valid amount received.';
      }
      final expectedCharge = selectedBillingPlan == 'temporary'
          ? 0
          : BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedBillingPlan);
      if (expectedCharge > 0 && !manualPaymentAmount &&
          !AppRepository.instance.isValidBookingPayment(
            amount: receivedAmount, due: expectedCharge,
            paymentStatus: initialPaymentStatus,
          )) {
        return initialPaymentStatus == 'paid'
            ? (hi ? 'Paid चुनने पर पूरी फीस की रकम दर्ज करें।' : 'For Paid, enter the full plan fee.')
            : (hi ? 'Advance रकम पूरी फीस से कम होनी चाहिए।' : 'Advance must be less than the full plan fee.');
      }
    }
    final bookingIssue = CustomerBookingEngine.bookingFormValidationIssue(
      fee: fee.text,
      days: days.toList(),
      time: time.text,
      eveningTime: eveningTime.text,
      walkSession: selectedSession,
      age: age.text,
      customAge: selectedAge == customAgeValue,
      duration: duration.text,
    );
    switch (bookingIssue) {
      case 'booking_fee_invalid':
        return hi ? 'वॉक की फीस भरें (₹0 भी डाल सकते हैं)।' : 'Enter the walk fee (₹0 is allowed).';
      case 'booking_days_required':
        return hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one walk day.';
      case 'booking_days_invalid':
        return hi ? 'कृपया सही वॉक दिन चुनें।' : 'Select valid walk days.';
      case 'booking_time_invalid':
        return hi ? 'चुने गए वॉक समय भरें।' : 'Set the time for each selected walk session.';
      case 'booking_age_or_duration_invalid':
        return hi ? 'कृपया सही उम्र और वॉक अवधि चुनें।'
            : 'Choose a valid age and walk duration.';
    }
    return null;
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      String? error;
      return Dialog.fullscreen(
        child: StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(
              title: Text(old == null ? (hi ? 'नया ग्राहक' : 'New customer')
                  : (hi ? 'ग्राहक एडिट करें' : 'Edit customer')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
            _customerField(name, hi ? 'ग्राहक का नाम (वैकल्पिक)' : 'Customer name (optional)'),
            _customerField(phone, hi ? 'फोन नंबर *' : 'Phone number *', keyboard: TextInputType.phone),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedPet,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'पेट का नाम * (चुनें या नया जोड़ें)' : 'Pet name * (select or add new)',
                helperText: hi ? 'ड्रॉपडाउन से सेव नाम चुनें या नया नाम जोड़ें।' : 'Choose a saved name or add a new one from the dropdown.',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: newPetValue,
                  child: Text(hi ? '+ नया पेट नाम लिखें' : '+ Enter a new pet name'),
                ),
                ...knownPetNames.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => refresh(() {
                selectedPet = value ?? newPetValue;
                if (selectedPet == newPetValue) {
                  pet.clear();
                } else {
                  pet.text = selectedPet;
                }
                error = null;
              }),
            ),
            if (selectedPet == newPetValue)
              _customerField(pet, hi ? 'पेट का नाम *' : 'Pet name *'),
            const SizedBox(height: 6),
            ...extraPetNames.asMap().entries.map((entry) => Row(children: [
              Expanded(child: _customerField(entry.value, hi ? 'अतिरिक्त पेट का नाम *' : 'Additional pet name *')),
              IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                onPressed: () => refresh(() { entry.value.dispose(); extraPetNames.removeAt(entry.key); })),
            ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () => refresh(() => extraPetNames.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(hi ? 'एक और पेट जोड़ें' : 'Add another pet'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBreed,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'नस्ल चुनें' : 'Choose breed',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: breedOptions.map((value) => DropdownMenuItem(
                value: value,
                child: Text(value),
              )).toList(),
              onChanged: (value) => refresh(() {
                selectedBreed = value ?? 'Other';
                if (selectedBreed == 'Other') {
                  breed.clear();
                } else {
                  breed.text = selectedBreed;
                }
                error = null;
              }),
            ),
            if (selectedBreed == 'Other')
              _customerField(breed, hi ? 'नस्ल का नाम लिखें' : 'Enter breed'),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedAge,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'उम्र (साल)' : 'Age (years)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...ageOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 0
                      ? (hi ? '1 साल से कम' : 'Under 1 year')
                      : (hi ? '$value साल' : '$value years')),
                )),
                DropdownMenuItem(
                  value: customAgeValue,
                  child: Text(hi ? 'अन्य उम्र' : 'Other age'),
                ),
              ],
              onChanged: (value) => refresh(() {
                selectedAge = value ?? 0;
                if (selectedAge == customAgeValue) {
                  age.clear();
                } else {
                  age.text = selectedAge.toString();
                }
                error = null;
              }),
            ),
            if (selectedAge == customAgeValue)
              _customerField(age, hi ? 'उम्र साल में लिखें' : 'Enter age in years', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            _customerField(addressFlat, hi ? 'फ्लैट / मकान नंबर *' : 'Flat / House Number *'),
            _customerField(addressSociety, hi ? 'सोसाइटी का नाम *' : 'Society Name *'),
            DropdownButtonFormField<String>(
              value: addressArea,
              decoration: InputDecoration(labelText: hi ? 'एरिया *' : 'Area *', border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
                DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
              ],
              onChanged: (v) => refresh(() => addressArea = v ?? addressArea),
            ),
            _customerField(addressCity, hi ? 'शहर / लोकेशन *' : 'City / Location *'),
            _customerField(addressPin, hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedBillingPlan,
              isExpanded: true,
              decoration: InputDecoration(labelText: hi ? 'अपना प्लान चुनें' : 'Choose Plan', border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'मंथली – सुबह + शाम ₹2,999' : 'Monthly – Morning + Evening ₹2,999')),
                DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'मंथली – एक वॉक ₹1,999' : 'Monthly – One walk ₹1,999')),
                DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75 प्रति वॉक' : 'Temporary – ₹75 per walk')),
              ],
              onChanged: (value) => refresh(() {
                selectedBillingPlan = value ?? 'monthly_both';
                if (selectedBillingPlan == 'monthly_both') { selectedSession = 'both'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'monthly_once') { selectedSession = 'morning'; fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); selectedDuration = 30; duration.text = '30'; }
                if (selectedBillingPlan == 'temporary') { fee.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString(); days.add(7); if (selectedSundaySession == 'off') selectedSundaySession = selectedSession; }
                if (initialPaymentStatus == 'paid') {
                  initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                } else if (initialPaymentStatus == 'advance') { initialPaidAmount.clear(); }
                error = null;
              }),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surface.withOpacity(0.65),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.payments_outlined, color: appOrange),
                    const SizedBox(width: 8),
                    Text(hi ? 'पेमेंट विवरण' : 'Payment Details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                    value: initialPaymentStatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: hi ? 'पेमेंट स्टेटस' : 'Payment Status',
                      prefixIcon: const Icon(Icons.verified_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(value: 'paid', child: Text(hi ? 'Paid – पूरी फीस' : 'Paid – Full plan amount')),
                      DropdownMenuItem(value: 'advance', child: Text(hi ? 'Advance – कुछ रकम' : 'Advance – Partial amount')),
                      DropdownMenuItem(value: 'pay_later', child: Text(hi ? 'Pay Later – बाद में देंगे' : 'Pay Later')),
                    ],
                    onChanged: (v) => refresh(() {
                      initialPaymentStatus = v ?? 'pay_later';
                      manualPaymentAmount = false;
                      if (initialPaymentStatus == 'paid') {
                        initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                      } else {
                        initialPaidAmount.clear();
                      }
                      error = null;
                    }),
                  ),
                  if (initialPaymentStatus != 'pay_later') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                      value: initialPaymentMethod,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: hi ? 'पेमेंट मेथड' : 'Payment Method',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(value: 'cash', child: Text(hi ? 'कैश' : 'Cash')),
                        DropdownMenuItem(value: 'upi', child: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI')),
                      ],
                      onChanged: (v) => refresh(() => initialPaymentMethod = v ?? 'cash'),
                    ),
                    const SizedBox(height: 8),
                    if (initialPaymentStatus == 'paid') ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: manualPaymentAmount,
                        title: Text(hi ? 'रकम मैन्युअली बदलें' : 'Enter amount manually'),
                        onChanged: (v) => refresh(() {
                          manualPaymentAmount = v ?? false;
                          if (!manualPaymentAmount) {
                            initialPaidAmount.text = BookingLifecycleEngine.upgradePlanFee(selectedBillingPlan).toString();
                          }
                        }),
                      ),
                    ],
                    TextField(
                      controller: initialPaidAmount,
                      readOnly: initialPaymentStatus == 'paid' && !manualPaymentAmount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                      decoration: InputDecoration(
                        labelText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम (₹) *' : 'Advance Amount (₹) *')
                          : (hi ? 'पेमेंट अमाउंट (₹)' : 'Payment Amount (₹)'),
                        prefixText: '₹ ',
                        helperText: initialPaymentStatus == 'advance'
                          ? (hi ? 'एडवांस रकम यहाँ दर्ज करें।' : 'Enter the advance received.')
                          : (hi ? 'प्लान की पूरी रकम अपने आप भरी है।' : 'Plan amount is filled automatically.'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(hi ? 'पेमेंट बाद में लिया जाएगा।' : 'Payment will be collected later.')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedSession,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक का समय चुनें' : 'Choose walk session',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ सुबह' : 'Only Morning')),
                DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ शाम' : 'Only Evening')),
                if (selectedBillingPlan != 'monthly_once')
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'सुबह और शाम दोनों' : 'Both Morning & Evening')),
              ],
              onChanged: selectedBillingPlan == 'monthly_both' ? null : (value) => refresh(() {
                selectedSession = value ?? 'morning';
                error = null;
              }),
            ),
            if (selectedSession != 'evening')
              _timePickerField(context, time, hi ? 'सुबह की वॉक का समय *' : 'Morning walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            if (selectedSession != 'morning')
              _timePickerField(context, eveningTime, hi ? 'शाम की वॉक का समय *' : 'Evening walk time *', allowEmpty: false, onChanged: () => refresh(() => error = null)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              value: selectedDuration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: hi ? 'वॉक की अवधि' : 'Walk duration',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                ...durationOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(hi ? '$value मिनट' : '$value minutes'),
                )),
                DropdownMenuItem(
                  value: customDurationValue,
                  child: Text(hi ? 'अन्य अवधि' : 'Custom duration'),
                ),
              ],
              onChanged: (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') ? null : (value) => refresh(() {
                selectedDuration = value ?? 30;
                if (selectedDuration == customDurationValue) {
                  duration.clear();
                } else {
                  duration.text = selectedDuration.toString();
                }
                error = null;
              }),
            ),
            if (selectedDuration == customDurationValue)
              _customerField(duration, hi ? 'अवधि मिनट में लिखें' : 'Enter duration in minutes', keyboard: TextInputType.number),
            if (selectedBillingPlan == 'temporary') Text(hi ? 'हर पूरी हुई वॉक पर ₹75 जोड़े जाएंगे।' : '₹75 is charged for each completed walk.'),
            if (selectedBillingPlan == 'monthly_once' || selectedBillingPlan == 'monthly_both') Text(hi ? 'मासिक फीस तय है। रविवार की बुकिंग नीचे अलग से चुनें।' : 'Fixed monthly fee. Set Sunday booking separately below.'),
            _customerField(notes, hi ? 'नोट्स' : 'Notes'),
            Align(alignment: Alignment.centerLeft, child: Text(hi ? 'वॉक के दिन' : 'Walk days')),
            Wrap(spacing: 2, children: List.generate(6, (i) => FilterChip(
              label: Text((hi
                  ? ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि']
                  : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])[i]),
              selected: days.contains(i + 1),
              onSelected: (v) => refresh(() {
                if (v) { days.add(i + 1); } else { days.remove(i + 1); }
                error = null;
              }),
            ))),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(hi ? 'Sunday Booking जोड़ें' : 'Add Sunday Booking'),
              subtitle: Text(selectedBillingPlan == 'temporary'
                  ? (hi ? 'टेम्पररी प्लान में Sunday अनिवार्य है।' : 'Sunday is included for Temporary bookings.')
                  : (hi ? 'चुनने पर Sunday का विकल्प खुलेगा।' : 'Choose this to set Sunday walks.')),
              value: days.contains(7),
              onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                if (value == true) {
                  days.add(7);
                  if (selectedSundaySession == 'off') selectedSundaySession = 'morning';
                } else {
                  days.remove(7);
                  selectedSundaySession = 'off';
                }
                error = null;
              }),
            ),
            if (days.contains(7)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
              menuMaxHeight: 320,
              dropdownColor: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
                value: selectedSundaySession == 'off' ? 'morning' : selectedSundaySession,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'Sunday Walk चुनें' : 'Select Sunday Walk',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'morning', child: Text(hi ? 'सिर्फ Morning' : 'Morning Only')),
                  DropdownMenuItem(value: 'evening', child: Text(hi ? 'सिर्फ Evening' : 'Evening Only')),
                  DropdownMenuItem(value: 'both', child: Text(hi ? 'Morning + Evening' : 'Morning + Evening')),
                ],
                onChanged: selectedBillingPlan == 'temporary' ? null : (value) => refresh(() {
                  selectedSundaySession = value ?? 'morning';
                  error = null;
                }),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.secondary,
                    side: BorderSide(color: Theme.of(context).colorScheme.secondary),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(hi ? 'रद्द करें' : 'Cancel'),
                )),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final problem = validate();
                    if (problem != null) { refresh(() => error = problem); return; }
                    showDialog<bool>(context: context, barrierDismissible: false, builder: (confirmContext) => AlertDialog(
                      title: Text(hi ? 'जानकारी जाँचें' : 'Review customer details'),
                      content: Text([
                        '${hi ? 'नाम' : 'Name'}: ${name.text.trim()}',
                        '${hi ? 'मोबाइल' : 'Mobile'}: ${phone.text.trim()}',
                        '${hi ? 'पता' : 'Address'}: ${[addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', ')}',
                        '${hi ? 'पेट' : 'Pets'}: ${[selectedPet == newPetValue ? pet.text.trim() : selectedPet, ...extraPetNames.map((e) => e.text.trim())].join(', ')}',
                        '${hi ? 'प्लान' : 'Plan'}: ${selectedBillingPlan}',
                        '${hi ? 'वॉक समय' : 'Walk session'}: ${selectedSession} • ${selectedSession == 'evening' ? eveningTime.text : time.text}${selectedSession == 'both' ? ' / ' + eveningTime.text : ''}',
                        '${hi ? 'दिन' : 'Days'}: ${(days.toList()..sort()).join(', ')}',
                        '${hi ? 'अवधि' : 'Duration'}: ${duration.text.trim()} min',
                        '${hi ? 'फीस' : 'Fee'}: ₹${fee.text.trim()} • ${hi ? 'पेमेंट' : 'Payment'}: ${initialPaymentStatus}${initialPaymentStatus == 'pay_later' ? '' : ' ₹' + initialPaidAmount.text.trim() + ' • ' + initialPaymentMethod}',
                      ].join('\n')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hi ? 'वापस जाएँ' : 'Go back')),
                        FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
                      ],
                    )).then((confirmed) { if (confirmed == true) Navigator.pop(dialogContext, true); });
                  },
                  child: Text(old == null ? (hi ? 'ग्राहक जोड़ें' : 'Add Customer') : (hi ? 'सेव करें' : 'Save')),
                )),
              ],
            ),
            const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (result == true) {
    final savedMorning = selectedSession == 'evening' ? eveningTime.text.trim() : time.text.trim();
    final savedEvening = selectedSession == 'both' ? eveningTime.text.trim() : '';
    final savedCustomerId = old?.id ?? nextNumericId(NumericIdCategory.customer, AppRepository.instance.customerIds(data));
    final previousBookings = old == null
        ? <WalkBooking>[]
        : AppRepository.instance.bookingsForCustomer(data, savedCustomerId);
    final initialBookingId = old?.bookingId.isNotEmpty == true
        ? old!.bookingId
        : previousBookings.isNotEmpty ? previousBookings.first.id : nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data));
    final existingPetIds = AppRepository.instance.petIds(data);
    final savedPets = <CustomerPet>[
      CustomerPet(
        id: old?.customerPets.first.id ??
            nextNumericId(NumericIdCategory.pet, existingPetIds),
        name: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
        breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
        age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
        notes: notes.text.trim(),
      ),
    ];
    for (final extraPet in extraPetNames.where((item) => item.text.trim().isNotEmpty)) {
      savedPets.add(CustomerPet(
        id: nextNumericId(
          NumericIdCategory.pet,
          [...existingPetIds, ...savedPets.map((item) => item.id)],
        ),
        name: extraPet.text.trim(),
      ));
    }
    final savedCustomer = WalkCustomer(
      id: savedCustomerId,
      name: name.text.trim(), phone: phone.text.trim(),
      address: [addressFlat.text.trim(), addressSociety.text.trim(), addressArea ?? '', addressCity.text.trim(), addressPin.text.trim()].where((v) => v.isNotEmpty).join(', '),
      addressFlat: addressFlat.text.trim(), addressSociety: addressSociety.text.trim(), addressArea: addressArea ?? '', addressCity: addressCity.text.trim(), addressPin: addressPin.text.trim(),
      pets: savedPets,
      petName: selectedPet == newPetValue ? pet.text.trim() : selectedPet,
      breed: selectedBreed == 'Other' ? breed.text.trim() : selectedBreed,
      age: int.tryParse(age.text.trim().isEmpty ? '0' : age.text.trim()) ?? 0,
      notes: notes.text.trim(),
      fee: int.tryParse(fee.text.trim().isEmpty ? '0' : fee.text.trim()) ?? 0,
      days: days.toList()..sort(), time: savedMorning,
      eveningTime: savedEvening, walkSession: selectedSession,
      billingPlan: selectedBillingPlan,
      sundaySession: selectedSundaySession,
      bookingId: initialBookingId,
      durationMinutes: int.tryParse(duration.text.trim().isEmpty ? '30' : duration.text.trim()) ?? 30,
      active: old?.active ?? true,
    );
    try {
      final initialBooking = AppRepository.instance.hasBooking(data, initialBookingId)
          ? null
          : WalkBooking(
              id: initialBookingId,
              customerId: savedCustomer.id,
              billingPlan: savedCustomer.billingPlan,
              startDate: BusinessTime.now(),
              fee: savedCustomer.fee,
              days: savedCustomer.days,
              time: savedCustomer.time,
              eveningTime: savedCustomer.eveningTime,
              walkSession: savedCustomer.walkSession,
              sundaySession: savedCustomer.sundaySession,
              durationMinutes: savedCustomer.durationMinutes,
              customTimes: savedCustomer.customTimes,
              petId: savedCustomer.customerPets.first.id,
              petName: savedCustomer.customerPets.first.name,
            );
      final received = initialPaymentStatus == 'pay_later'
          ? 0
          : (int.tryParse(initialPaidAmount.text.trim()) ?? 0);
      final initialPayment = received > 0
          ? FinanceEntry(
              id: nextNumericId(NumericIdCategory.finance, const []),
              title: savedCustomer.name,
              amount: received,
              date: BusinessTime.now(),
              note: 'Initial booking payment',
              customerId: savedCustomer.id,
              bookingId: initialBookingId,
              paymentMethod: initialPaymentMethod,
              paymentStatus: initialPaymentStatus == 'paid' ? 'paid' : 'advance',
            )
          : null;
      await AppRepository.instance.saveCustomerBundle(data, 
        savedCustomer,
        booking: initialBooking,
        payment: initialPayment?.toJson(),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 52),
            title: Text(hi ? 'सफलतापूर्वक सेव हुआ!' : 'Saved Successfully!'),
            content: Text(hi ? 'ग्राहक, बुकिंग और पेमेंट की जानकारी सेव हो गई है।' : 'Customer, booking and payment details have been saved successfully.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_rounded, color: Colors.red, size: 52),
            title: Text(hi ? 'सेव नहीं हो पाया' : 'Save Failed'),
            content: Text((hi
              ? 'Cloud में डेटा सेव नहीं हुआ। इंटरनेट कनेक्शन जाँचें और फिर से कोशिश करें।'
              : 'Your data could not be saved to Cloud. Check your internet connection and try again.') + '\\n\\n' + error.toString()),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.secondary,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onSecondary,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(hi ? 'ठीक है' : 'OK'),
              ),
            ],
          ),
        );
        try { await AppRepository.instance.loadAppData(data); } catch (_) {}
      }
    }
  }

  for (final c in [name, phone, addressFlat, addressSociety, addressCity, addressPin, pet, breed, age, time,
    eveningTime, fee, duration, notes, initialPaidAmount, ...extraPetNames]) { c.dispose(); }
}


Widget _timePickerField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  required bool allowEmpty,
  required VoidCallback onChanged,
}) {
  final parts = controller.text.split(':');
  final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
  final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final initial = hour != null && minute != null && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
      ? TimeOfDay(hour: hour, minute: minute)
      : const TimeOfDay(hour: 7, minute: 0);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: allowEmpty && controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear time',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              )
            : null,
      ),
      child: InkWell(
        onTap: () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: initial,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
              child: child!,
            ),
          );
          if (selected == null) return;
          controller.text = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 20),
              const SizedBox(width: 10),
              Text(controller.text.isEmpty ? '—' : formatStoredTime(controller.text)),
            ],
          ),
        ),
      ),
    ),
  );
}


Widget _customerField(TextEditingController c, String label, {TextInputType? keyboard}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(controller: c, keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    )));
