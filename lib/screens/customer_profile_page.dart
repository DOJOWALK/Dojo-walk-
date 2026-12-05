import 'package:flutter/material.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';
import '../services/auth_service.dart';
import '../data/app_repository.dart';
import '../data/billing_engine.dart';
import '../data/customer_booking_engine.dart';
import '../data/booking_lifecycle_engine.dart';
import '../data/finance_data.dart';
import 'customer_profile_edit_pages.dart';
import '../utils/time_format.dart';
import '../utils/booking_walk_design.dart';
import '../utils/numeric_ids.dart';
import '../utils/business_time.dart';

Widget _previewLine(String label, int amount, {String? note, bool bold = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(child: Text(note == null ? label : '$label • $note',
          style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
        Text('₹$amount', style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
      ]),
    );

Future<void> _recordBookingPayment(BuildContext context, WalkBooking booking, WalkCustomer customer, AppData appData, bool hi) async {
  final finance = FinanceData();
  try {
    await AppRepository.instance.loadFinance(finance);
  } catch (error) {
    finance.dispose();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi
            ? 'Cloud से Finance डेटा नहीं मिला। इंटरनेट जाँचकर दोबारा कोशिश करें।'
            : 'Could not load Finance data from Cloud. Check your connection and retry.'),
      ));
    }
    return;
  }
  final now = BusinessTime.now();
  final charge = AppRepository.instance.bookingCharge(appData, booking, month: now);
  final received = AppRepository.instance.bookingPaymentsReceived(
    appData, finance, booking, month: now,
  );
  final due = (charge - received).clamp(0, 1 << 31);
  final amount = TextEditingController();
  String status = 'advance';
  String method = 'cash';
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, refresh) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(hi ? 'Booking पेमेंट दर्ज करें' : 'Record booking payment', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(hi ? 'इस महीने की फीस ₹$charge • मिला ₹$received • बाकी ₹$due' : 'This month: charge ₹$charge • received ₹$received • due ₹$due',
            style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'advance', label: Text(hi ? 'Advance' : 'Advance')),
              ButtonSegment(value: 'paid', label: Text(hi ? 'Paid' : 'Paid')),
            ],
            selected: {status},
            onSelectionChanged: (value) => refresh(() => status = value.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: amount, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: hi ? 'मिली हुई रकम (₹)' : 'Amount received (₹)', prefixText: '₹ ')),
          const SizedBox(height: 12),
          Text(hi ? 'पेमेंट का तरीका' : 'Payment method'),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'cash', label: Text(hi ? 'कैश' : 'Cash'), icon: const Icon(Icons.payments_outlined)),
              ButtonSegment(value: 'upi', label: Text(hi ? 'ऑनलाइन UPI' : 'Online UPI'), icon: const Icon(Icons.phone_android)),
            ],
            selected: {method},
            onSelectionChanged: (value) => refresh(() => method = value.first),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final paymentIssue = BillingEngine.bookingPaymentFormIssue(
                amount: amount.text, due: due, paymentStatus: status,
              );
              if (paymentIssue != null) {
                final message = due <= 0
                    ? (hi ? 'इस महीने कोई बाकी रकम नहीं है।' : 'There is no outstanding amount this month.')
                    : status == 'paid'
                        ? (hi ? 'Paid करने के लिए बाकी पूरी रकम ₹' + due.toString() + ' दर्ज करें।' : 'To mark Paid, enter the full remaining amount ₹' + due.toString() + '.')
                        : (hi ? 'Advance बाकी रकम से कम होना चाहिए।' : 'Advance must be less than the remaining due.');
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
                return;
              }
              Navigator.pop(sheetContext, true);
            },
            child: Text(hi ? 'पेमेंट सेव करें' : 'Save payment'),
          ),
        ]),
      ),
    ),
  );
  final value = int.tryParse(amount.text.trim());
  if (result == true && value != null && value > 0) {
    try {
      await AppRepository.instance.addPayment(finance, FinanceEntry(
        id: nextNumericId(NumericIdCategory.finance, const []),
        title: customer.name,
        amount: value,
        date: BusinessTime.now(),
        note: status == 'advance' ? 'Booking advance' : 'Booking paid',
        customerId: customer.id,
        bookingId: booking.id,
        paymentMethod: method,
        paymentStatus: status,
      ));
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(hi
              ? 'Cloud में पेमेंट सेव नहीं हुआ। इंटरनेट जाँचकर दोबारा कोशिश करें।'
              : 'Payment was not saved to Cloud. Check your connection and retry.'),
          duration: const Duration(seconds: 6),
        ));
      }
    }
  }
  amount.dispose();
  finance.dispose();
}

Future<void> _shareCustomerPeriodPdf(BuildContext context, AppData data, WalkCustomer customer, bool monthly, bool hi) async {
  final now = BusinessTime.now();
  final initialStart = monthly ? DateTime(now.year, now.month) : now.subtract(const Duration(days: 6));
  final range = await showDateRangePicker(
    context: context, firstDate: DateTime(2000), lastDate: DateTime(now.year + 2, 12, 31),
    initialDateRange: DateTimeRange(start: initialStart, end: DateTime(now.year, now.month, now.day)),
    helpText: hi ? 'रिपोर्ट की तारीख चुनें' : 'Select report dates',
    saveText: hi ? 'शेयर करें' : 'Share',
  );
  if (range == null || !context.mounted) return;
  final records = AppRepository.instance.customerCompletedWalks(
    data,
    customerId: customer.id,
    startInclusive: DateTime(range.start.year, range.start.month, range.start.day),
    endExclusive: DateTime(range.end.year, range.end.month, range.end.day + 1),
    ascending: true,
  );
  if (records.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'चुनी तारीखों में पूरी वॉक नहीं मिली।' : 'No completed walks found in this period.')));
    return;
  }
  final walkSummary = AppRepository.instance.walkAnalyticsSummary(records);
  final meters = walkSummary.totalDistanceMeters;
  final seconds = walkSummary.totalDurationSeconds;
  final pee = walkSummary.totalPeeCount;
  final poop = walkSummary.totalPoopCount;
  String date(DateTime d) => '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year}';
  final totalKm = (meters / 1000).toStringAsFixed(2);
  final action = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(hi ? 'PDF प्रीव्यू' : 'PDF Preview'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('DOJO WALK • ${monthly ? 'MONTHLY' : 'WEEKLY'} REPORT',
              style: const TextStyle(fontWeight: FontWeight.bold, color: BookingWalkDesign.primary)),
            const SizedBox(height: 8),
            Text('${customer.petName} • ${customer.name}'),
            Text('${date(range.start)} - ${date(range.end)}'),
            const Divider(),
            Text('${hi ? 'कुल वॉक' : 'Total walks'}: ${records.length}'),
            Text('${hi ? 'कुल दूरी' : 'Total distance'}: $totalKm km'),
            Text('${hi ? 'कुल समय' : 'Total duration'}: ${seconds ~/ 60} min'),
            Text('Pee: $pee • Poop: $poop'),
            const Divider(),
            ...records.take(12).map((w) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('${date(w.startedAt.toLocal())} • ${formatClock(w.startedAt)} • ${w.durationSeconds ~/ 60} min • ${(w.distanceMeters / 1000).toStringAsFixed(2)} km'),
            )),
            if (records.length > 12)
              Text(hi ? 'और ${records.length - 12} वॉक PDF में दिखाई जाएंगी।' : 'And ${records.length - 12} more walks will appear in the PDF.'),
            const SizedBox(height: 8),
            Text(hi ? 'PDF अपने आप नहीं बनेगी। आप इसे WhatsApp पर शेयर कर सकते हैं या फोन में स्थायी रूप से सेव कर सकते हैं।' : 'The PDF is created only when requested. You can share it or save a permanent copy on your phone.',
              style: Theme.of(context).textTheme.bodySmall),
          ],
        )),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, null), child: Text(hi ? 'रद्द करें' : 'Cancel')),
        OutlinedButton.icon(onPressed: () => Navigator.pop(dialogContext, 'save'),
          icon: const Icon(Icons.download_outlined), label: Text(hi ? 'फोन में सेव' : 'Save to phone')),
        FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, 'share'),
          icon: const Icon(Icons.share), label: Text(hi ? 'WhatsApp शेयर' : 'Share')),
      ],
    ),
  );
  if (action == null || !context.mounted) return;

  final pdf = pw.Document();
  pdf.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(30), build: (_) => [
    pw.Container(padding: const pw.EdgeInsets.all(18), decoration: pw.BoxDecoration(
      color: PdfColor.fromHex('#FFF1E5'), border: pw.Border.all(color: PdfColor.fromHex('#F47B20')),
      borderRadius: pw.BorderRadius.circular(10)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('DOJO WALK', style: pw.TextStyle(fontSize: 24,fontWeight: pw.FontWeight.bold,color: PdfColor.fromHex('#F47B20'))),
        pw.SizedBox(height: 5), pw.Text(monthly ? 'MONTHLY WALK REPORT' : 'WEEKLY WALK REPORT',style: pw.TextStyle(fontSize: 12,fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10), pw.Text(customer.petName,style: pw.TextStyle(fontSize: 20,fontWeight: pw.FontWeight.bold)),
        pw.Text('Customer: ${customer.name}  |  Phone: ${customer.phone}'),
        pw.Text('Period: ${date(range.start)} - ${date(range.end)}'),
      ])),
    pw.SizedBox(height: 16),
    pw.Wrap(spacing: 8,runSpacing: 8,children: [
      _pdfSummary('TOTAL WALKS','${records.length}'),
      _pdfSummary('DISTANCE','${(meters/1000).toStringAsFixed(2)} km'),
      _pdfSummary('DURATION','${seconds~/60} min'),
      _pdfSummary('PEE','$pee'), _pdfSummary('POOP','$poop'),
    ]),
    pw.SizedBox(height: 18),
    pw.Text('WALK DETAILS',style: pw.TextStyle(fontSize: 14,fontWeight: pw.FontWeight.bold,color: PdfColor.fromHex('#F47B20'))),
    pw.SizedBox(height: 8),
    pw.Table.fromTextArray(
      headers: ['Date','Time','Duration','Distance','Pee','Poop'],
      data: records.map((w) {
        final s=w.startedAt.toLocal(); final f=w.finishedAt?.toLocal();
        return [date(s),'${formatClock(s)} - ${f==null?'-':formatClock(f)}','${w.durationSeconds~/60} min',
          w.distanceMeters>=1000?'${(w.distanceMeters/1000).toStringAsFixed(2)} km':'${w.distanceMeters.toStringAsFixed(0)} m','${w.peeCount}','${w.poopCount}'];
      }).toList(),
      headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#F47B20')),
      headerStyle: pw.TextStyle(color: PdfColors.white,fontWeight: pw.FontWeight.bold,fontSize:9),
      cellStyle: const pw.TextStyle(fontSize:8), cellPadding: const pw.EdgeInsets.all(6),
      border: pw.TableBorder.all(color: PdfColor.fromHex('#E5E5E5'),width:.5)),
    pw.SizedBox(height: 20),
    pw.Center(child: pw.Text('Thank you for choosing DOJO WALK!',style: pw.TextStyle(fontSize:12,fontWeight: pw.FontWeight.bold,color:PdfColor.fromHex('#F47B20')))),
  ]));
  try {
    final bytes=await pdf.save();
    final safe=customer.petName.replaceAll(RegExp(r'[^A-Za-z0-9_-]'),'_');
    final fileName='DOJO-WALK-${monthly?'Monthly':'Weekly'}-$safe.pdf';
    if (action == 'save') {
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: hi ? 'PDF फोन में सेव करें' : 'Save PDF to phone',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        bytes: bytes,
      );
      if (context.mounted && savedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(hi ? 'PDF फोन में सेव हो गई।' : 'PDF saved to your selected phone location.'),
        ));
      }
    } else {
      await Share.shareXFiles([XFile.fromData(bytes,mimeType:'application/pdf',name:fileName)],
        text:'🐾 DOJO WALK – ${monthly?'Monthly':'Weekly'} Walk Report: ${customer.petName}',
        subject:'DOJO WALK ${monthly?'Monthly':'Weekly'} Report');
    }
  } catch (_) {
    if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(hi?'PDF सेव या शेयर नहीं हो सकी।':'Could not save or share PDF.')));
  }
}

pw.Widget _pdfSummary(String label,String value) => pw.Container(
  width: 150, padding: const pw.EdgeInsets.all(10),
  decoration: pw.BoxDecoration(color:PdfColor.fromHex('#FFF7F0'),border:pw.Border.all(color:PdfColor.fromHex('#F5D5BC'))),
  child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
    pw.Text(label,style:pw.TextStyle(fontSize:8,color:PdfColor.fromHex('#777777'))),
    pw.SizedBox(height:4),pw.Text(value,style:pw.TextStyle(fontSize:13,fontWeight: pw.FontWeight.bold)),
  ]));

class _CustomerPaymentHistory extends StatefulWidget {
  const _CustomerPaymentHistory({required this.customerId, required this.bookingIds, required this.hi});
  final String customerId;
  final Set<String> bookingIds;
  final bool hi;
  @override State<_CustomerPaymentHistory> createState() => _CustomerPaymentHistoryState();
}

class _CustomerPaymentHistoryState extends State<_CustomerPaymentHistory> {
  late final FinanceData _finance = FinanceData();
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await AppRepository.instance.loadFinance(finance);
      if (mounted) setState(() { _loading = false; _error = null; });
    } catch (error) {
      if (mounted) setState(() { _loading = false; _error = error; });
    }
  }

  @override
  void didUpdateWidget(covariant _CustomerPaymentHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customerId != widget.customerId ||
        oldWidget.bookingIds.length != widget.bookingIds.length ||
        !oldWidget.bookingIds.containsAll(widget.bookingIds)) {
      _loading = true;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _finance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _finance,
    builder: (context, _) {
      if (_loading) {
        return const Card(child: Padding(padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator())));
      }
      if (_error != null) {
        return Card(child: Padding(padding: const EdgeInsets.all(16),
          child: Text(widget.hi ? 'पेमेंट हिस्ट्री लोड नहीं हो सकी।' : 'Could not load payment history.')));
      }
      final entries = AppRepository.instance.paymentsForCustomer(
        _finance,
        customerId: widget.customerId,
        bookingIds: widget.bookingIds,
      );
      if (entries.isEmpty) {
        return Card(child: Padding(padding: const EdgeInsets.all(16),
          child: Text(widget.hi ? 'अभी कोई पेमेंट रिकॉर्ड नहीं है।' : 'No payment records yet.')));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(widget.hi ? 'कुल पेमेंट: ${entries.length}' : 'Payments (${entries.length})',
            style: Theme.of(context).textTheme.bodySmall)),
        ...entries.take(2).map((entry) => Card(child: ListTile(
          leading: const Icon(Icons.payments_outlined, color: BookingWalkDesign.primary),
          title: Text('₹${entry.amount} • ${entry.paymentStatus == 'paid' ? 'Paid' : 'Advance'}'),
          subtitle: Text('${entry.date.day}/${entry.date.month}/${entry.date.year} • ${entry.paymentMethod.toUpperCase()}'),
        ))),
        if (entries.length > 2)
          Builder(builder: (context) {
            var expanded = false;
            return StatefulBuilder(builder: (context, refresh) => Card(child: ExpansionTile(
              onExpansionChanged: (value) => refresh(() => expanded = value),
              title: Text(expanded
                ? (widget.hi ? 'कम पेमेंट दिखाएँ' : 'Show less')
                : (widget.hi ? 'सभी पेमेंट देखें (${entries.length})' : 'View all payments (${entries.length})')),
              children: [SizedBox(height: 320, child: ListView(primary: false, children: entries.skip(2).map((entry) => ListTile(
                leading: const Icon(Icons.payments_outlined),
                title: Text('₹${entry.amount} • ${entry.paymentStatus == 'paid' ? 'Paid' : 'Advance'}'),
                subtitle: Text('${entry.date.day}/${entry.date.month}/${entry.date.year} • ${entry.paymentMethod.toUpperCase()}'),
              )).toList()))],
            )));
          }),
      ]);
    },
  );
}

class CustomerProfilePage extends StatelessWidget {
  const CustomerProfilePage({super.key, required this.data, required this.customer, required this.onAddBooking});
  final AppData data;
  final WalkCustomer customer;
  final VoidCallback onAddBooking;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: data,
      builder: (context, _) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final c = AppRepository.instance.customerById(data, customer.id) ?? customer;
    final history = AppRepository.instance.walkHistoryForCustomer(data, c.id);
    final completedHistory = AppRepository.instance.customerCompletedWalks(
      data, customerId: c.id,
    );
    final now = BusinessTime.now();
    final thisMonthWalks = AppRepository.instance.customerCompletedWalks(
      data,
      customerId: c.id,
      startInclusive: DateTime(now.year, now.month),
      endExclusive: DateTime(now.year, now.month + 1),
    ).length;
    final currentMonthCharge = AppRepository.instance.customerCharge(
      data,
      c,
      bookings: customerBookings,
      month: now,
    );
    final dayNames = hi
      ? ['सोमवार','मंगलवार','बुधवार','गुरुवार','शुक्रवार','शनिवार','रविवार']
      : ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
    final selectedDays = c.days.map((d) => dayNames[d - 1]).join(', ');
    return Scaffold(
      appBar: AppBar(
        title: Text(hi ? 'ग्राहक प्रोफाइल' : 'Customer profile'),
        actions: [
          PopupMenuButton<String>(
            tooltip: hi ? 'और विकल्प' : 'More options',
            onSelected: (value) {
              if (value == 'add_booking') {
                onAddBooking();
              } else if (value == 'weekly_report') {
                _shareCustomerPeriodPdf(context, data, c, false, hi);
              } else if (value == 'monthly_report') {
                _shareCustomerPeriodPdf(context, data, c, true, hi);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'add_booking',
                child: Row(children: [
                  const Icon(Icons.add_circle_outline),
                  const SizedBox(width: 10),
                  Text(hi ? 'Booking जोड़ें' : 'Add Booking'),
                ]),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'weekly_report',
                child: Row(children: [
                  const Icon(Icons.date_range_outlined),
                  const SizedBox(width: 10),
                  Text(hi ? 'Weekly Report' : 'Weekly Report'),
                ]),
              ),
              PopupMenuItem(
                value: 'monthly_report',
                child: Row(children: [
                  const Icon(Icons.calendar_month_outlined),
                  const SizedBox(width: 10),
                  Text(hi ? 'Monthly Report' : 'Monthly Report'),
                ]),
              ),
            ],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Row(children: [
          const CircleAvatar(radius: 30, backgroundColor: Color(0x1FF47B20),
            child: Icon(Icons.person, color: BookingWalkDesign.secondary, size: 30)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name, style: Theme.of(context).textTheme.titleLarge),
            Text(c.active ? (hi ? 'सेवा सक्रिय' : 'Service active') : (hi ? 'सेवा रोकी गई' : 'Service paused'),
              style: TextStyle(color: c.active ? Colors.green : Colors.orange, fontWeight: FontWeight.w600)),
          ])),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditCustomerNamePage(data: data, customer: c))),
            child: Text(hi ? 'नाम एडिट' : 'Edit name')),
        ]))),
        const SizedBox(height: 12),
        _section(context, hi ? 'मोबाइल नंबर' : 'Mobile number', [
          _detail(hi ? 'नंबर' : 'Number', c.phone),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChangeCustomerPhonePage(data: data, customer: c))),
            icon: const Icon(Icons.edit, size: 18), label: Text(hi ? 'नंबर बदलें' : 'Change number'))),
        ]),
        _section(context, hi ? 'पेट की जानकारी' : 'Pet details', [
          ...c.customerPets.map((pet) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(contentPadding: EdgeInsets.zero, title: Text(pet.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([pet.breed, if (pet.age > 0) '${pet.age} years', pet.notes].where((v) => v.isNotEmpty).join(' • ')),
              trailing: PopupMenuButton<String>(onSelected: (value) {
                if (value == 'edit') Navigator.push(context, MaterialPageRoute(builder: (_) => EditCustomerPetPage(data: data, customer: c, pet: pet)));
                if (value == 'remove') removeCustomerPet(context, data, c, pet, hi);
              }, itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(hi ? 'एडिट करें' : 'Edit')),
                if (c.customerPets.length > 1) PopupMenuItem(value: 'remove', child: Text(hi ? 'हटाएँ' : 'Remove')),
              ])),
            const Divider(height: 1),
          ])),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddCustomerPetPage(data: data, customer: c))),
            icon: const Icon(Icons.add), label: Text(hi ? 'पेट जोड़ें' : 'Add pet'))),
        ]),
        _section(context, hi ? 'पता' : 'Address', [
          _detail(hi ? 'पूरा पता' : 'Full address', c.address),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditCustomerAddressPage(data: data, customer: c))),
            icon: const Icon(Icons.edit, size: 18), label: Text(hi ? 'पता एडिट करें' : 'Edit address'))),
        ]),
        _section(context, hi ? 'वॉक शेड्यूल' : 'Walk schedule', [
          _detail(hi ? 'दिन' : 'Days', selectedDays),
          if (c.walkSession == 'evening')
            _detail(hi ? 'शाम का समय' : 'Evening time', formatStoredTime(c.time))
          else ...[
            _detail(hi ? 'सुबह का समय' : 'Morning time', formatStoredTime(c.time)),
            if (c.walkSession == 'both' && c.eveningTime.isNotEmpty)
              _detail(hi ? 'शाम का समय' : 'Evening time', formatStoredTime(c.eveningTime)),
          ],
          _detail(hi ? 'अवधि' : 'Duration', '${c.durationMinutes} min'),
          _detail(hi ? 'फीस प्लान' : 'Billing plan', c.billingPlan == 'monthly_both' ? (hi ? 'मंथली – 2 वॉक' : 'Monthly – 2 walks') : c.billingPlan == 'monthly_once' ? (hi ? 'मंथली – 1 वॉक' : 'Monthly – 1 walk') : c.billingPlan == 'temporary' ? (hi ? 'टेम्पररी – ₹75/वॉक' : 'Temporary – ₹75/walk') : (hi ? 'कस्टम' : 'Custom')),
          _detail(hi ? 'फीस' : 'Fee', c.billingPlan == 'monthly_both' ? '₹2,999 / माह' : c.billingPlan == 'monthly_once' ? '₹1,999 / माह' : c.billingPlan == 'temporary' ? '₹75 / walk' : '₹${c.fee}'),
          _detail(hi ? 'इस महीने की वॉक फीस' : 'This month’s walk charge', '₹$currentMonthCharge'),
          if (c.billingPlan == 'temporary') _detail(hi ? 'इस महीने पूरी वॉक' : 'Completed walks this month', '$thisMonthWalks × ₹75'),
        ]),

        Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(hi ? 'बुकिंग हिस्ट्री (${customerBookings.length})' : 'Booking history (${customerBookings.length})', style: Theme.of(context).textTheme.titleLarge)),
        ...customerBookings.take(2).map((booking) => Card(child: Column(children: [
          ListTile(
          leading: Icon(booking.isOpen ? Icons.event_available : Icons.event_busy,
            color: booking.isOpen ? Colors.green : Colors.grey),
          title: Text('${booking.petName.isNotEmpty ? '${booking.petName} • ' : ''}' + (booking.billingPlan == 'makeup' ? (hi ? 'Make-up Walk • एक बार' : 'Make-up Walk • One-time') : booking.billingPlan == 'monthly_both' ? 'Morning + Evening • ₹2,999/month'
            : booking.billingPlan == 'monthly_once' ? 'One walk daily • ₹1,999/month'
            : booking.billingPlan == 'temporary' ? 'Temporary • ₹75/walk' : 'Other existing plan')),
          subtitle: Text('Start: ${booking.startDate.day}/${booking.startDate.month}/${booking.startDate.year}'
            + (booking.closedAt == null ? ' • Open' : ' • Cancelled: ${booking.closedAt!.day}/${booking.closedAt!.month}/${booking.closedAt!.year}')
            + (booking.customTimes.isNotEmpty ? '\n${booking.customTimes.join(' • ')} • ${booking.durationMinutes} min • ₹${booking.fee}' : '')),
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => BookingDetailsPage(data: data, customer: c, booking: booking))),
          trailing: const Icon(Icons.chevron_right),
          ),
        ]))),
        if (customerBookings.length > 2)
          Builder(builder: (context) {
            var expanded = false;
            return StatefulBuilder(builder: (context, refresh) => Card(child: ExpansionTile(
              onExpansionChanged: (value) => refresh(() => expanded = value),
              title: Text(expanded
                ? (hi ? 'कम बुकिंग दिखाएँ' : 'Show less')
                : (hi ? 'सभी बुकिंग देखें (${customerBookings.length})' : 'View all bookings (${customerBookings.length})')),
              children: [SizedBox(height: 320, child: ListView(primary: false, children: customerBookings.skip(2).map((booking) => ListTile(
                leading: Icon(booking.isOpen ? Icons.event_available : Icons.event_busy),
                title: Text('${booking.petName.isNotEmpty ? '${booking.petName} • ' : ''}' + (booking.billingPlan == 'makeup' ? (hi ? 'Make-up Walk • एक बार' : 'Make-up Walk • One-time') : booking.billingPlan == 'monthly_both' ? 'Morning + Evening • ₹2,999/month'
                  : booking.billingPlan == 'monthly_once' ? 'One walk daily • ₹1,999/month'
                  : booking.billingPlan == 'temporary' ? 'Temporary • ₹75/walk' : 'Other existing plan')),
                subtitle: Text('Start: ${booking.startDate.day}/${booking.startDate.month}/${booking.startDate.year}'),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => BookingDetailsPage(data: data, customer: c, booking: booking))),
              )).toList()))],
            )));
          }),
        const SizedBox(height: 12),
        Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(hi ? 'पेमेंट हिस्ट्री' : 'Payment history', style: Theme.of(context).textTheme.titleLarge)),
        _CloudBillingHistory(customerId: c.id, hi: hi),
        _CustomerPaymentHistory(customerId: c.id, bookingIds: customerBookings.map((b) => b.id).toSet(), hi: hi),
      ]),
    );
      });
  }

  Widget _section(BuildContext context, String title, List<Widget> children) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      ...children,
    ])),
  );


  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: 4, child: Text(label,
        style: const TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500))),
      const SizedBox(width: 12),
      Expanded(flex: 6, child: Text(value.isEmpty ? '-' : value,
        textAlign: TextAlign.end,
        style: const TextStyle(color: Color(0xFF334155), fontSize: 13, fontWeight: FontWeight.w700))),
    ]),
  );
}


class BookingDetailsPage extends StatefulWidget {
  const BookingDetailsPage({super.key, required this.data, required this.customer, required this.booking});
  final AppData data;
  final WalkCustomer customer;
  final WalkBooking booking;

  @override
  State<BookingDetailsPage> createState() => _BookingDetailsPageState();
}

class _BookingDetailsPageState extends State<BookingDetailsPage> {
  final FinanceData _finance = FinanceData();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPayments();
  }

  Future<void> _loadPayments() async {
    try {
      await AppRepository.instance.loadFinance(finance);
    } catch (_) {
      // Keep the details page usable even if payment history is temporarily unavailable.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _finance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.data, _finance]),
      builder: (context, _) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final booking = AppRepository.instance.bookingById(widget.data, widget.booking.id) ?? widget.booking;
    final customer = AppRepository.instance.customerById(widget.data, widget.customer.id) ?? widget.customer;
    final payments = AppRepository.instance.paymentsForBooking(
      _finance,
      booking.id,
    );
    final received = AppRepository.instance.paymentsTotal(payments);
    final makeUpWalks = AppRepository.instance.makeUpWalksForBooking(
      widget.data, customerId: customer.id, bookingId: booking.id,
    );
    final makeUpIds = <String>{};
    final relatedWalks = AppRepository.instance.walksForBookingAndMakeUps(
      widget.data, customerId: customer.id, bookingId: booking.id,
      makeUpBookingIds: makeUpIds,
    );
    final days = booking.days.map((day) => hi
      ? ['सोम','मंगल','बुध','गुरु','शुक्र','शनि','रवि'][day - 1]
      : ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][day - 1]).join(', ');
    final plan = booking.billingPlan == 'monthly_both'
      ? (hi ? 'सुबह + शाम • ₹2,999/माह' : 'Morning + Evening • ₹2,999/month')
      : booking.billingPlan == 'monthly_once'
        ? (hi ? 'एक वॉक रोज • ₹1,999/माह' : 'One walk daily • ₹1,999/month')
        : booking.billingPlan == 'temporary'
          ? (hi ? 'टेम्पररी • ₹75/वॉक' : 'Temporary • ₹75/walk')
          : (hi ? 'अन्य पुराना प्लान • ₹${booking.fee}' : 'Other existing plan • ₹${booking.fee}');
    return Scaffold(
      appBar: AppBar(
        title: Text(hi ? 'Booking Details' : 'Booking Details'),
        actions: [
          PopupMenuButton<String>(
            tooltip: hi ? 'और विकल्प' : 'More options',
            onSelected: (value) {
              if (value == 'update') _updateBooking(booking, hi);
              if (value == 'upgrade') _upgradeBooking(booking, customer, hi);
              if (value == 'close') _cancelBooking(booking, hi);
            },
            itemBuilder: (_) => [
              if (booking.isOpen) ...[
                PopupMenuItem(
                  value: 'update',
                  child: Row(children: [
                    const Icon(Icons.edit_calendar),
                    const SizedBox(width: 10),
                    Text(hi ? 'Booking Update करें' : 'Update Booking'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'upgrade',
                  child: Row(children: [
                    const Icon(Icons.upgrade),
                    const SizedBox(width: 10),
                    Text(hi ? 'Booking Upgrade करें' : 'Upgrade Booking'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'close',
                  child: Row(children: [
                    const Icon(Icons.event_busy, color: Colors.red),
                    const SizedBox(width: 10),
                    Text(hi ? 'Booking Cancel करें' : 'Cancel booking'),
                  ]),
                ),
              ],
            ],
          ),
        ],
      ),
      body: Container(
        color: BookingWalkDesign.page,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: BookingWalkDesign.primary,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [BoxShadow(color: Color(0x22475569), blurRadius: 16, offset: Offset(0, 7))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 54, height: 54,
                    decoration: BoxDecoration(color: BookingWalkDesign.primary, borderRadius: BorderRadius.circular(17)),
                    child: const Icon(Icons.pets_rounded, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 13),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(booking.petName.isEmpty ? (customer.petName.isEmpty ? customer.name : customer.petName) : booking.petName,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(customer.name, style: const TextStyle(color: Color(0xFFDCE3EC), fontSize: 13)),
                  ])),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: booking.isOpen ? const Color(0x3322C55E) : const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      booking.isOpen ? (hi ? 'चालू' : 'ACTIVE') : 'CANCELLED',
                      style: TextStyle(color: booking.isOpen ? const Color(0xFF86EFAC) : Colors.white,
                        fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .5),
                    ),
                  ),
                ]),
                const SizedBox(height: 18),
                Text(plan, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Text(
                  '${hi ? 'शुरू हुई' : 'Started'} • ${booking.startDate.day}/${booking.startDate.month}/${booking.startDate.year}',
                  style: const TextStyle(color: Color(0xFFDCE3EC), fontSize: 12),
                ),
                const SizedBox(height: 5),
                Text('Booking ID • ${booking.id}',
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFFFE8D6), fontSize: 10, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _bookingMetric(
                hi ? 'फीस' : 'Booking fee', '₹${booking.fee}', Icons.currency_rupee_rounded, BookingWalkDesign.primary)),
              const SizedBox(width: 10),
              Expanded(child: _bookingMetric(
                hi ? 'पेमेंट मिला' : 'Received', '₹$received', Icons.account_balance_wallet_outlined, BookingWalkDesign.success)),
            ]),
            const SizedBox(height: 14),
            _bookingSection(
              hi ? 'Make-up Walks' : 'Make-up Walks',
              Icons.event_repeat_outlined,
              [
                if (makeUpWalks.isEmpty)
                  Text(hi ? 'अभी कोई Make-up Walk नहीं है' : 'No make-up walks yet',
                    style: const TextStyle(color: Color(0xFF64748B))),
                ...makeUpWalks.map((item) {
                  final target = DateTime.tryParse(item['scheduledAt']?.toString() ?? '');
                  final source = DateTime.tryParse(item['sourceAt']?.toString() ?? '');
                  if (target == null) return const SizedBox.shrink();
                  String dateTime(DateTime value) =>
                    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year} • ${TimeOfDay.fromDateTime(value).format(context)}';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: BookingWalkDesign.softPrimary,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(hi ? 'जिस वॉक की भरपाई हो रही है' : 'Original walk being covered',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: BookingWalkDesign.secondary)),
                        const SizedBox(height: 5),
                        if (source != null)
                          _detail(hi ? 'पुरानी तारीख और समय' : 'Original date & time', dateTime(source))
                        else
                          _detail(hi ? 'पुरानी वॉक' : 'Original walk', hi ? 'रिकॉर्ड उपलब्ध नहीं है' : 'Original walk record is unavailable'),
                        const Divider(height: 18),
                        Text(hi ? 'Make-up वॉक का समय' : 'Make-up walk schedule',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: BookingWalkDesign.secondary)),
                        const SizedBox(height: 5),
                        _detail(hi ? 'नई तारीख और समय' : 'New date & time', dateTime(target)),
                        _detail('Booking ID', booking.id),
                        Text(hi ? 'अतिरिक्त शुल्क नहीं' : 'No additional charge',
                          style: const TextStyle(fontSize: 12, color: BookingWalkDesign.secondary)),
                      ]),
                    ),
                  );
                }),
              ],
            ),
            const SizedBox(height: 14),
            _bookingSection(
              hi ? 'कस्टमर की जानकारी' : 'Customer information',
              Icons.person_outline_rounded,
              [
                _detail(hi ? 'कस्टमर' : 'Customer', customer.name),
                _detail(hi ? 'फोन' : 'Phone', customer.phone),
                _detail(hi ? 'पता' : 'Address', customer.address),
                _detail(hi ? 'डॉग का नाम' : 'Dog name', booking.petName.isNotEmpty ? booking.petName : customer.petName),
                _detail(hi ? 'नस्ल' : 'Breed', customer.breed),
                _detail(hi ? 'उम्र' : 'Age', customer.age > 0 ? '${customer.age} ${hi ? 'वर्ष' : 'years'}' : '-'),
                _detail(hi ? 'नोट्स' : 'Notes', customer.notes),
              ],
            ),
            const SizedBox(height: 14),
            _bookingSection(
              hi ? 'वॉक रिकॉर्ड और Walk IDs' : 'Walk records & Walk IDs',
              Icons.directions_walk_rounded,
              [
                if (relatedWalks.isEmpty)
                  Text(hi ? 'अभी इस बुकिंग की कोई वॉक एंट्री नहीं है' : 'No walk entries for this booking yet',
                    style: const TextStyle(color: Color(0xFF64748B))),
                ...relatedWalks.map((walk) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: const Color(0xFFE8EDF2)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(
                          '${walk.scheduledAt.day.toString().padLeft(2, '0')}/${walk.scheduledAt.month.toString().padLeft(2, '0')}/${walk.scheduledAt.year} • ${TimeOfDay.fromDateTime(walk.scheduledAt).format(context)}',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: BookingWalkDesign.secondary))),
                        Text(walk.isMakeUp ? 'MAKE-UP WALK' : walk.status.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: BookingWalkDesign.primary)),
                      ]),
                      const SizedBox(height: 4),
                      if (walk.isMakeUp && walk.makeUpFor != null)
                        _detail(hi ? 'किस वॉक के बदले' : 'For missed walk', '${walk.makeUpFor!.day}/${walk.makeUpFor!.month}/${walk.makeUpFor!.year}'),
                      _detail('Walk ID', walk.id),
                      if (walk.finishedAt != null)
                        _detail(hi ? 'पूरी हुई' : 'Finished', '${walk.finishedAt!.day}/${walk.finishedAt!.month}/${walk.finishedAt!.year} • ${TimeOfDay.fromDateTime(walk.finishedAt!).format(context)}'),
                    ]),
                  ),
                )),
              ],
            ),
            const SizedBox(height: 14),
            _bookingSection(
              hi ? 'शेड्यूल और जानकारी' : 'Schedule & details',
              Icons.calendar_month_rounded,
              [
                _detail(hi ? 'दिन' : 'Days', days.isEmpty ? '-' : days),
                _detail(hi ? 'समय' : 'Time', booking.customTimes.isNotEmpty ? booking.customTimes.join(' • ') : booking.walkSession == 'both' ? '${booking.time} • ${booking.eveningTime}' : booking.walkSession == 'evening' ? booking.eveningTime : booking.time),
                _detail(hi ? 'वॉक अवधि' : 'Walk duration', '${booking.durationMinutes} min'),
                if (booking.billingPlan != 'temporary' && booking.nextPaymentDate != null)
                  _detail(hi ? 'अगली पेमेंट तारीख' : 'Next payment date', '${booking.nextPaymentDate!.day}/${booking.nextPaymentDate!.month}/${booking.nextPaymentDate!.year}'),
                if (booking.closedAt != null) ...[
                  _detail(hi ? 'Cancel तारीख' : 'Cancelled date', '${booking.closedAt!.day}/${booking.closedAt!.month}/${booking.closedAt!.year}'),
                  if (booking.closeReason.isNotEmpty) _detail(hi ? 'Cancel करने का कारण' : 'Cancellation reason', booking.closeReason),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _bookingSection(
              hi ? 'पहचान और IDs' : 'Identifiers',
              Icons.badge_outlined,
              [
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  title: Text(hi ? 'Booking और Customer IDs' : 'Booking & Customer IDs',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BookingWalkDesign.secondary)),
                  subtitle: Text('${relatedWalks.length} ${hi ? 'Walk Records' : 'walk records'}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                  children: [
                    _detail('Booking ID', booking.id),
                    _detail('Customer ID', customer.id),
                    _detail('Pet ID', booking.petId.isNotEmpty ? booking.petId : (customer.pets.isNotEmpty ? customer.pets.first.id : '-')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            _bookingSection(
              hi ? 'पेमेंट हिस्ट्री' : 'Payment history',
              Icons.receipt_long_rounded,
              [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(hi ? 'कुल ${payments.length} पेमेंट एंट्री' : '${payments.length} payment entries',
                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w600)),
                  Text('₹$received', style: const TextStyle(color: BookingWalkDesign.secondary, fontSize: 20, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 10),
                if (_loading)
                  const Center(child: Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator()))
                else if (payments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(hi ? 'अभी कोई पेमेंट नहीं है' : 'No payments recorded yet',
                      style: const TextStyle(color: Color(0xFF64748B))),
                  )
                else
                  ...payments.map((entry) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE8EDF2)),
                    ),
                    child: Row(children: [
                      Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(color: BookingWalkDesign.softPrimary, borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.payments_outlined, color: BookingWalkDesign.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(entry.paymentStatus == 'paid' ? 'Paid' : 'Advance',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: BookingWalkDesign.secondary)),
                        const SizedBox(height: 3),
                        Text('${entry.date.day}/${entry.date.month}/${entry.date.year} • ${entry.paymentMethod == 'upi' ? 'UPI' : 'Cash'}${entry.note.isEmpty ? '' : ' • ${entry.note}'}',
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                      ])),
                      const SizedBox(width: 8),
                      Text('₹${entry.amount}', style: const TextStyle(fontWeight: FontWeight.w800, color: BookingWalkDesign.secondary)),
                    ]),
                  )),
              ],
            ),
            if (booking.isOpen) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: BookingWalkDesign.secondary, foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                onPressed: () async {
                  await _recordBookingPayment(context, booking, customer, widget.data, hi);
                  await AppRepository.instance.loadFinance(finance);
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.add_card_rounded),
                label: Text(hi ? 'Advance / Paid दर्ज करें' : 'Record Advance / Paid'),
              ),
            ],
          ],
        ),
      ),
    );
      });
  }

  Widget _bookingMetric(String label, String value, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFE8EDF2))),
    child: Row(children: [
      Container(width: 38, height: 38, decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: color, size: 19)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: BookingWalkDesign.secondary, fontSize: 17, fontWeight: FontWeight.w800)),
      ])),
    ]),
  );

  Widget _bookingSection(String title, IconData icon, List<Widget> children) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19),
      border: Border.all(color: const Color(0xFFE8EDF2)),
      boxShadow: const [BoxShadow(color: Color(0x0A475569), blurRadius: 12, offset: Offset(0, 4))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(color: BookingWalkDesign.softPrimary, borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: BookingWalkDesign.primary, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: const TextStyle(color: BookingWalkDesign.secondary, fontSize: 15, fontWeight: FontWeight.w800))),
      ]),
      const Divider(height: 24, color: Color(0xFFE8EDF2)),
      ...children,
    ]),
  );

  Map<String, dynamic> _bookingScheduleSnapshot(WalkBooking booking) => {
    'days': booking.days,
    'time': booking.time,
    'eveningTime': booking.eveningTime,
    'walkSession': booking.walkSession,
    'sundaySession': booking.sundaySession,
    'customTimes': booking.customTimes,
    'scheduleOverrides': booking.scheduleOverrides,
  };

  List<Map<String, dynamic>> _bookingScheduleHistory(
    WalkBooking booking,
    DateTime effectiveFrom,
  ) {
    final now = BusinessTime.now();
    final today = BusinessTime.at(now.year, now.month, now.day);
    final history = booking.scheduleHistory.isNotEmpty
        ? booking.scheduleHistory.map((entry) => Map<String, dynamic>.from(entry)).toList()
        : <Map<String, dynamic>>[];
    if (history.isEmpty && booking.scheduleEffectiveFrom != null &&
        booking.previousSchedule != null) {
      history.add({
        'effectiveFrom': BusinessTime.serializeWall(booking.scheduleEffectiveFrom!),
        'schedule': booking.previousSchedule,
      });
    }

    Map<String, dynamic>? pendingSnapshot;
    if (booking.scheduleEffectiveFrom != null &&
        booking.scheduleEffectiveFrom!.isAfter(today)) {
      final pendingBoundary = BusinessTime.at(
        booking.scheduleEffectiveFrom!.year,
        booking.scheduleEffectiveFrom!.month,
        booking.scheduleEffectiveFrom!.day,
      );
      for (final entry in history) {
        final at = BusinessTime.tryParse(entry['effectiveFrom'] as String?);
        if (at != null && BusinessTime.at(at.year, at.month, at.day) == pendingBoundary) {
          final snapshot = entry['schedule'];
          if (snapshot is Map) {
            pendingSnapshot = Map<String, dynamic>.from(snapshot);
            break;
          }
        }
      }
      pendingSnapshot ??= booking.previousSchedule;
      history.removeWhere((entry) {
        final at = BusinessTime.tryParse(entry['effectiveFrom'] as String?);
        return at != null && BusinessTime.at(at.year, at.month, at.day) == pendingBoundary;
      });
    }

    history.add({
      'effectiveFrom': BusinessTime.serializeWall(effectiveFrom),
      'schedule': pendingSnapshot ?? _bookingScheduleSnapshot(booking),
    });
    return history;
  }

  bool _bookingScheduleChanged(
    WalkBooking booking,
    List<int> days,
    String time,
    String eveningTime,
    List<String> customTimes,
  ) {
    if (days.length != booking.days.length) return true;
    for (var index = 0; index < days.length; index++) {
      if (days[index] != booking.days[index]) return true;
    }
    if (time != booking.time || eveningTime != booking.eveningTime) return true;
    if (customTimes.length != booking.customTimes.length) return true;
    for (var index = 0; index < customTimes.length; index++) {
      if (customTimes[index] != booking.customTimes[index]) return true;
    }
    return false;
  }

  DateTime _tomorrowBusinessDate() {
    final now = BusinessTime.now();
    final tomorrow = BusinessTime.at(now.year, now.month, now.day).add(const Duration(days: 1));
    return tomorrow;
  }

  Future<void> _updateBooking(WalkBooking booking, bool hi) async {
    var morning = booking.time;
    var evening = booking.eveningTime.isEmpty ? '18:00' : booking.eveningTime;
    var selectedDays = <int>{...booking.days};
    var customTimes = <String>[...booking.customTimes];
    DateTime? nextPaymentDate = booking.nextPaymentDate;
    Future<String?> pickTime(String value) async {
      final parts = value.split(':');
      final parsedHour = parts.isNotEmpty ? int.tryParse(parts[0]) : null;
      final parsedMinute = parts.length > 1 ? int.tryParse(parts[1]) : null;
      final initialTime = TimeOfDay(
        hour: parsedHour != null && parsedHour >= 0 && parsedHour <= 23
            ? parsedHour : 7,
        minute: parsedMinute != null && parsedMinute >= 0 && parsedMinute <= 59
            ? parsedMinute : 0,
      );
      final picked = await showTimePicker(
        context: context,
        initialTime: initialTime,
      );
      if (picked == null) return null;
      return '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: Text(hi ? 'Booking Update करें' : 'Update Booking'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (customTimes.isNotEmpty) ...[
              for (var index = 0; index < customTimes.length; index++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(hi ? 'कस्टम समय ${index + 1}' : 'Custom time ${index + 1}'),
                  subtitle: Text(customTimes[index]),
                  trailing: const Icon(Icons.access_time),
                  onTap: () async {
                    final value = await pickTime(customTimes[index]);
                    if (value != null) refresh(() => customTimes[index] = value);
                  },
                ),
            ] else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  booking.walkSession == 'evening'
                      ? (hi ? 'शाम का समय' : 'Evening time')
                      : (hi ? 'सुबह / पहला समय' : 'Morning / first walk'),
                ),
                subtitle: Text(morning),
                trailing: const Icon(Icons.access_time),
                onTap: () async { final v = await pickTime(morning); if (v != null) refresh(() => morning = v); },
              ),
              if (booking.walkSession == 'both')
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(hi ? 'शाम का समय' : 'Evening time'),
                  subtitle: Text(evening),
                  trailing: const Icon(Icons.access_time),
                  onTap: () async { final v = await pickTime(evening); if (v != null) refresh(() => evening = v); },
                ),
            ],
            const Divider(),
            Text(hi ? 'वॉक के दिन' : 'Walking days'),
            Text(hi ? 'Schedule में बदलाव अगले दिन से लागू होंगे।' : 'Schedule changes take effect from tomorrow.', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
            Wrap(spacing: 4, children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label: Text(hi ? ['सोम','मंगल','बुध','गुरु','शुक्र','शनि','रवि'][day-1] : ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][day-1]),
                  selected: selectedDays.contains(day),
                  onSelected: (value) => refresh(() { value ? selectedDays.add(day) : selectedDays.remove(day); }),
                ),
            ]),
            if (booking.billingPlan != 'temporary') ...[
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(hi ? 'अगली पेमेंट तारीख' : 'Next payment date'),
                subtitle: Text(nextPaymentDate == null
                  ? (hi ? 'अभी सेट नहीं है' : 'Not set')
                  : '${nextPaymentDate!.day}/${nextPaymentDate!.month}/${nextPaymentDate!.year}'),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final now = BusinessTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: nextPaymentDate ?? now,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) refresh(() => nextPaymentDate = DateTime(picked.year, picked.month, picked.day));
                },
              ),
              if (nextPaymentDate != null)
                TextButton(onPressed: () => refresh(() => nextPaymentDate = null),
                  child: Text(hi ? 'पेमेंट तारीख हटाएँ' : 'Clear payment date')),
            ],
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hi ? 'सेव करें' : 'Save')),
        ],
      )),
    );
    if (saved != true || !mounted) return;
    final selectedDayList = selectedDays.toList()..sort();
    final daysIssue = CustomerBookingEngine.bookingDaysIssue(selectedDayList);
    if (daysIssue != null) {
      final message = daysIssue == 'booking_days_required'
          ? (hi ? 'कम से कम एक दिन चुनें।' : 'Select at least one day.')
          : (hi ? 'चुने हुए दिन सही नहीं हैं।' : 'Selected days are invalid.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    // Validate the schedule representation that actually drives recurring walks.
    final timeIssue = CustomerBookingEngine.bookingTimeIssue(
      time: morning,
      eveningTime: evening,
      walkSession: booking.walkSession,
      customTimes: customTimes,
    );
    if (timeIssue != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        hi ? 'हर चुने हुए वॉक सेशन का सही समय सेट करें।' : 'Set a valid time for every selected walk session.',
      )));
      return;
    }
    final scheduleChanged = _bookingScheduleChanged(
      booking, selectedDayList, morning, evening, customTimes,
    );
    final updated = WalkBooking(
      id: booking.id,
      customerId: booking.customerId,
      billingPlan: booking.billingPlan,
      startDate: booking.startDate,
      endDate: booking.endDate,
      closedAt: booking.closedAt,
      closeReason: booking.closeReason,
      fee: booking.fee,
      days: selectedDayList,
      time: morning,
      eveningTime: evening,
      walkSession: booking.walkSession,
      sundaySession: booking.sundaySession,
      durationMinutes: booking.durationMinutes,
      customTimes: customTimes,
      scheduleOverrides: booking.scheduleOverrides,
      scheduleEffectiveFrom: scheduleChanged ? _tomorrowBusinessDate() : booking.scheduleEffectiveFrom,
      previousSchedule: scheduleChanged ? null : booking.previousSchedule,
      scheduleHistory: scheduleChanged
          ? _bookingScheduleHistory(booking, _tomorrowBusinessDate())
          : booking.scheduleHistory,
      petId: booking.petId,
      petName: booking.petName,
      parentBookingId: booking.parentBookingId,
      sourceWalkId: booking.sourceWalkId,
      nextPaymentDate: booking.billingPlan == 'temporary' ? null : nextPaymentDate,
      createdAt: booking.createdAt,
      updatedAt: booking.updatedAt,
    );
    try {
      await AppRepository.instance.saveBooking(widget.data, updated);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Booking अपडेट हो गई।' : 'Booking updated.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Booking Cloud में सेव नहीं हुई।' : 'Booking could not be saved to Cloud.')));
    }
  }

  Future<void> _upgradeBooking(WalkBooking booking, WalkCustomer customer, bool hi) async {
    var selectedPlan = const ['monthly_both', 'monthly_once', 'temporary'].contains(booking.billingPlan) ? booking.billingPlan : 'monthly_both';
    final finance = FinanceData();
    int oldMonthCharge;
    int oldMonthReceived;
    try {
      await AppRepository.instance.loadFinance(finance);
      oldMonthCharge = AppRepository.instance.bookingCharge(widget.data, booking);
      oldMonthReceived = AppRepository.instance.bookingPaymentsReceived(widget.data, finance, booking);
    } catch (_) {
      finance.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi
          ? 'Charge Preview के लिए Cloud Finance डेटा नहीं मिला।'
          : 'Cloud finance data is unavailable for the charge preview.')));
      }
      return;
    }
    finance.dispose();
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: Text(hi ? 'नया प्लान चुनें' : 'Choose new plan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
          value: selectedPlan,
          items: [
            DropdownMenuItem(value: 'monthly_both', child: Text(hi ? 'सुबह + शाम – ₹2,999/माह' : 'Morning + Evening – ₹2,999/month')),
            DropdownMenuItem(value: 'monthly_once', child: Text(hi ? 'एक वॉक रोज़ – ₹1,999/माह' : 'One walk daily – ₹1,999/month')),
            DropdownMenuItem(value: 'temporary', child: Text(hi ? 'टेम्पररी – ₹75/पूरी वॉक' : 'Temporary – ₹75/completed walk')),
          ],
          onChanged: (value) => refresh(() => selectedPlan = value ?? booking.billingPlan),
            ),
            const SizedBox(height: 14),
            Builder(builder: (_) {
              final newCharge = BookingLifecycleEngine.upgradePlanMonthlyCharge(selectedPlan);
              final combinedCharge = oldMonthCharge + newCharge;
              final due = (combinedCharge - oldMonthReceived).clamp(0, 1 << 31);
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF0E2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hi ? 'इस महीने का Charge Preview' : 'Current-month Charge Preview',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 7),
                    _previewLine(hi ? 'पुरानी Booking' : 'Existing booking', oldMonthCharge),
                    _previewLine(hi ? 'नई Booking' : 'New booking', newCharge,
                      note: selectedPlan == 'temporary'
                        ? (hi ? 'पूरी हुई नई वॉक पर ₹75' : '₹75 per completed new walk')
                        : null),
                    const Divider(height: 14),
                    _previewLine(hi ? 'कुल Charge' : 'Combined charge', combinedCharge, bold: true),
                    _previewLine(hi ? 'पुरानी Booking में मिला' : 'Received on old booking', oldMonthReceived),
                    _previewLine(hi ? 'अनुमानित बाकी' : 'Estimated remaining', due, bold: true),
                    const SizedBox(height: 5),
                    Text(hi
                      ? 'पुरानी और नई Booking दोनों का Charge इसी महीने लागू हो सकता है। Payment पुरानी Booking से नई Booking में ट्रांसफर नहीं होगा।'
                      : 'Both bookings may be chargeable in this month. Payments remain linked to the original booking and are not transferred.',
                      style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              );
            }),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(
            onPressed: BookingLifecycleEngine.upgradePlanIssue(
              currentPlan: booking.billingPlan,
              selectedPlan: selectedPlan,
            ) != null ? null : () => Navigator.pop(dialogContext, selectedPlan),
            child: Text(hi ? 'Upgrade करें' : 'Upgrade'),
          ),
        ],
      )),
    );
    if (selected == null || !mounted) return;
    final session = BookingLifecycleEngine.upgradePlanSession(
      selected,
      booking.walkSession,
    );
    final upgraded = WalkBooking(
      id: nextNumericId(NumericIdCategory.booking, AppRepository.instance.bookingIds(data)),
      customerId: booking.customerId, billingPlan: selected,
      startDate: BusinessTime.now(),
      fee: BookingLifecycleEngine.upgradePlanFee(selected),
      days: booking.days, time: booking.time, eveningTime: booking.eveningTime,
      walkSession: session, sundaySession: booking.sundaySession,
      durationMinutes: booking.durationMinutes, petId: booking.petId, petName: booking.petName,
      customTimes: booking.customTimes,
      scheduleOverrides: booking.scheduleOverrides,
      nextPaymentDate: selected == 'temporary' ? null : booking.nextPaymentDate,
    );
    try {
      await AppRepository.instance.replaceBookingBundle(widget.data, booking.id, upgraded);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Booking Upgrade हो गई। पुरानी हिस्ट्री सुरक्षित है।' : 'Booking upgraded. Previous history is preserved.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'Upgrade Cloud में सेव नहीं हुआ।' : 'Upgrade could not be saved to Cloud.')));
    }
  }

  Future<void> _cancelBooking(WalkBooking booking, bool hi) async {
    const reasons = BookingLifecycleEngine.cancellationReasons;
    final detailsController = TextEditingController();
    String? selectedReason;
    String? cancellationIssue;
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refreshDialog) => AlertDialog(
          title: Text(hi ? 'Booking Cancel करें?' : 'Cancel this booking?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(hi
                  ? 'इस तारीख से आगे की scheduled walks रुक जाएँगी। पुरानी walks और payments सुरक्षित रहेंगी।'
                  : 'Future scheduled walks will stop. Existing walk history and payments will be preserved.'),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: selectedReason,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: hi ? 'रद्द करने का कारण *' : 'Cancellation reason *',
                  border: const OutlineInputBorder(),
                ),
                items: reasons.map((item) => DropdownMenuItem(
                  value: item,
                  child: Text(item == 'Time issue' ? (hi ? 'समय की समस्या' : item)
                    : item == 'Customer unavailable' ? (hi ? 'ग्राहक उपलब्ध नहीं' : item)
                    : item == 'Misbehaviour' ? (hi ? 'गलत व्यवहार' : item)
                    : item == 'Price / budget issue' ? (hi ? 'कीमत / बजट की समस्या' : item)
                    : item == 'Service no longer required' ? (hi ? 'अब सेवा की जरूरत नहीं' : item)
                    : item == 'Pet health issue' ? (hi ? 'पालतू की स्वास्थ्य समस्या' : item)
                    : item == 'Relocation' ? (hi ? 'घर बदलना / स्थानांतरण' : item)
                    : (hi ? 'अन्य' : item)),
                )).toList(),
                onChanged: (value) => refreshDialog(() {
                  selectedReason = value;
                  cancellationIssue = null;
                }),
              ),
              if (selectedReason == 'Other') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: detailsController,
                  maxLines: 2,
                  onChanged: (_) => refreshDialog(() => cancellationIssue = null),
                  decoration: InputDecoration(
                    labelText: hi ? 'कारण का विवरण *' : 'Please specify *',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (cancellationIssue != null) ...[
                const SizedBox(height: 8),
                Text(
                  cancellationIssue == 'cancellation_reason_required'
                      ? (hi ? 'कृपया कारण चुनें।' : 'Please select a reason.')
                      : cancellationIssue == 'cancellation_other_details_required'
                          ? (hi ? 'कृपया अन्य कारण का विवरण लिखें।' : 'Please specify the Other reason.')
                          : (hi ? 'मान्य कारण चुनें।' : 'Choose a valid reason.'),
                  style: const TextStyle(color: Colors.red),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(hi ? 'वापस' : 'Back'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                final issue = BookingLifecycleEngine.cancellationFormIssue(
                  selectedReason: selectedReason,
                  otherDetails: detailsController.text,
                );
                if (issue != null) {
                  refreshDialog(() => cancellationIssue = issue);
                  return;
                }
                final value = BookingLifecycleEngine.cancellationFormValue(
                  selectedReason: selectedReason!,
                  otherDetails: detailsController.text,
                );
                Navigator.pop(dialogContext, value);
              },
              child: Text(hi ? 'पुष्टि करें और Cancel करें' : 'Confirm cancellation'),
            ),
          ],
        ),
      ),
    );
    detailsController.dispose();
    if (reason == null || !mounted) return;
    try {
      await AppRepository.instance.cancelBooking(widget.data, booking.id, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(hi ? 'Booking Cancel कर दी गई' : 'Booking cancelled')),
        );
        setState(() {});
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(hi
            ? 'Booking Cloud में Cancel नहीं हुई। इंटरनेट जाँचकर दोबारा कोशिश करें।'
            : 'Booking was not cancelled in Cloud. Check your connection and retry.'),
        ));
      }
    }
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: const TextStyle(color: Colors.grey))),
      Expanded(child: Text(value.isEmpty ? '-' : value)),
    ]),
  );
}


/// Reads the authoritative billing ledger without merging it into the legacy
/// FinanceData payment list. This keeps historical ledger entries separate
/// from legacy payment records until the reconciliation migration is complete.
class _CloudBillingHistory extends StatefulWidget {
  const _CloudBillingHistory({required this.customerId, required this.hi});
  final String customerId;
  final bool hi;

  @override
  State<_CloudBillingHistory> createState() => _CloudBillingHistoryState();
}

class _CloudBillingHistoryState extends State<_CloudBillingHistory> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _bills = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _CloudBillingHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customerId != widget.customerId) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final path = '/v1/billing/bills?customerId=${Uri.encodeQueryComponent(widget.customerId)}';
      final response = await AuthService.instance.getAuthenticatedJson(path);
      final raw = response['bills'];
      if (raw is! List) throw const FormatException('Invalid billing history response');
      final bills = raw.whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item)).toList();
      if (!mounted) return;
      setState(() {
        _bills = bills;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = widget.hi
            ? 'Cloud Billing History अभी उपलब्ध नहीं है। पुरानी Payment History नीचे अलग दिखाई दे रही है।'
            : 'Cloud billing history is not available yet. Legacy payment history remains shown separately below.';
        _loading = false;
      });
    }
  }

  String _date(dynamic value) {
    if (value is! String || value.isEmpty) return '—';
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return value;
    return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
  }

  String _status(String value) => value.replaceAll('_', ' ').toUpperCase();

  Future<void> _showInvoice(Map<String, dynamic> bill) async {
    try {
      final id = bill['id']?.toString() ?? '';
      if (id.isEmpty) return;
      final response = await AuthService.instance.getAuthenticatedJson(
        '/v1/billing/invoices/${Uri.encodeComponent(id)}',
      );
      final raw = response['invoice'];
      if (raw is! Map) throw const FormatException('Invalid invoice details');
      final invoice = Map<String, dynamic>.from(raw);
      if (!mounted) return;
      final payments = (invoice['payments'] as List? ?? const [])
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final adjustments = (invoice['adjustments'] as List? ?? const [])
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(invoice['invoiceNumber']?.toString() ?? 'Invoice'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${widget.hi ? 'Billing Status' : 'Billing status'}: ${_status(invoice['billingStatus']?.toString() ?? '')}'),
                  Text('${widget.hi ? 'Payment Status' : 'Payment status'}: ${_status(invoice['paymentStatus']?.toString() ?? '')}'),
                  const Divider(),
                  _previewLine(widget.hi ? 'कुल बिल' : 'Billed', (invoice['finalAmount'] as num?)?.toInt() ?? 0),
                  _previewLine(widget.hi ? 'मिला' : 'Received', (invoice['receivedAmount'] as num?)?.toInt() ?? 0),
                  _previewLine(widget.hi ? 'रिफंड' : 'Refunded', (invoice['refundedAmount'] as num?)?.toInt() ?? 0),
                  _previewLine(widget.hi ? 'बाकी' : 'Outstanding', (invoice['outstandingAmount'] as num?)?.toInt() ?? 0, bold: true),
                  const Divider(),
                  Text(widget.hi ? 'भुगतान लेन-देन' : 'Payment transactions',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                  if (payments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(widget.hi ? 'अभी कोई भुगतान दर्ज नहीं है।' : 'No payments recorded yet.'),
                    ),
                  for (final payment in payments)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('₹${(payment['amount'] as num?)?.toInt() ?? 0} • ${payment['method'] ?? ''}'),
                      subtitle: Text('${_date(payment['paidAt'])}${(payment['reference']?.toString().isNotEmpty ?? false) ? ' • ${payment['reference']}' : ''}'),
                    ),
                  if (adjustments.isNotEmpty) ...[
                    const Divider(),
                    Text(widget.hi ? 'समायोजन / रिफंड' : 'Adjustments & refunds',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                    for (final adjustment in adjustments)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text('${_status(adjustment['type']?.toString() ?? '')} • ₹${(adjustment['amount'] as num?)?.toInt() ?? 0}'),
                        subtitle: Text(adjustment['reason']?.toString() ?? ''),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(widget.hi ? 'बंद करें' : 'Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(widget.hi ? 'Invoice details लोड नहीं हो सकीं।' : 'Could not load invoice details.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Card(child: Padding(
        padding: EdgeInsets.all(14),
        child: Center(child: CircularProgressIndicator()),
      ));
    }
    if (_error != null) {
      return Card(child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(_error!),
      ));
    }
    if (_bills.isEmpty) {
      return Card(child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(widget.hi
            ? 'नए Billing Ledger में अभी कोई Bill नहीं है।'
            : 'No bills have been recorded in the new billing ledger yet.'),
      ));
    }
    return Column(
      children: _bills.map((bill) {
        final status = bill['billingStatus']?.toString() ?? 'draft';
        final paymentStatus = bill['paymentStatus']?.toString() ?? 'unpaid';
        final invoice = bill['invoiceNumber']?.toString() ?? bill['id']?.toString() ?? '';
        final start = _date(bill['billingPeriodStart']);
        final end = _date(bill['billingPeriodEnd']);
        final finalAmount = (bill['finalAmount'] as num?)?.toInt() ?? 0;
        final received = (bill['receivedAmount'] as num?)?.toInt() ?? 0;
        final outstanding = (bill['outstandingAmount'] as num?)?.toInt() ?? 0;
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _showInvoice(bill),
            child: Padding(
              padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(invoice,
                    style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text(_status(status),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 5),
                Text('$start – $end',
                  style: Theme.of(context).textTheme.bodySmall),
                const Divider(height: 18),
                _previewLine(widget.hi ? 'कुल बिल' : 'Billed', finalAmount),
                _previewLine(widget.hi ? 'मिला' : 'Received', received),
                _previewLine(widget.hi ? 'बाकी' : 'Outstanding', outstanding,
                  bold: outstanding > 0),
                const SizedBox(height: 5),
                Text('${widget.hi ? 'Payment' : 'Payment'}: ${_status(paymentStatus)}',
                  style: Theme.of(context).textTheme.bodySmall),
              ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
