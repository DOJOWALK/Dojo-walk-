import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../data/finance_data.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.data});
  final AppData data;
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final FinanceData finance = FinanceData();
  bool financeLoading = true;

  @override
  void initState() {
    super.initState();
    finance.load().then((_) {
      if (mounted) setState(() => financeLoading = false);
    });
  }

  @override
  void dispose() {
    finance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.data, finance]),
      builder: (context, _) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final completed = widget.data.walks.where((w) => w.finishedAt != null && !w.customerUnavailable && w.status != 'missed').toList();
    final totalSeconds = completed.fold<int>(0, (sum, w) => sum + w.durationSeconds);
    final totalMeters = completed.fold<double>(0, (sum, w) => sum + w.distanceMeters);
    final today = DateUtils.dateOnly(DateTime.now());
    final todayWalks = completed.where((w) => DateUtils.isSameDay(w.startedAt, today)).length;
    final monthWalks = completed.where((w) => w.startedAt.year == today.year && w.startedAt.month == today.month).length;
    final monthPayments = finance.payments.where((e) => e.date.year == today.year && e.date.month == today.month).fold<int>(0, (s, e) => s + e.amount);
    final monthExpenses = finance.expenses.where((e) => e.date.year == today.year && e.date.month == today.month).fold<int>(0, (s, e) => s + e.amount);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'रिपोर्ट और विश्लेषण' : 'Reports & Analytics')),
      body: AnimatedBuilder(
        animation: finance,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(hi ? 'आपकी वॉक का सारांश' : 'Walking summary', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            _MetricCard(icon: Icons.check_circle_outline, title: hi ? 'कुल पूरी वॉक' : 'Completed walks', value: completed.length.toString()),
            _MetricCard(icon: Icons.today_outlined, title: hi ? 'आज की वॉक' : "Today's walks", value: todayWalks.toString()),
            _MetricCard(icon: Icons.calendar_month_outlined, title: hi ? 'इस महीने की वॉक' : 'Walks this month', value: monthWalks.toString()),
            _MetricCard(icon: Icons.route_outlined, title: hi ? 'कुल रिकॉर्ड दूरी' : 'Total recorded distance', value: '${(totalMeters / 1000).toStringAsFixed(2)} km'),
            _MetricCard(icon: Icons.timer_outlined, title: hi ? 'कुल वॉक समय' : 'Total walk time', value: '${hours}h ${minutes}m'),
            const SizedBox(height: 18),
            Text(hi ? 'इस महीने का वित्तीय सारांश' : 'This month’s finance summary', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (financeLoading) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
            else ...[
              _MetricCard(icon: Icons.payments_outlined, title: hi ? 'मिली हुई पेमेंट' : 'Payments received', value: '₹$monthPayments'),
              _MetricCard(icon: Icons.receipt_long_outlined, title: hi ? 'कुल खर्च' : 'Expenses', value: '₹$monthExpenses'),
              _MetricCard(icon: Icons.account_balance_outlined, title: hi ? 'नेट रकम' : 'Net amount', value: '₹${monthPayments - monthExpenses}'),
            ],
            const SizedBox(height: 10),
            Text(hi
              ? 'वित्तीय रिपोर्ट दर्ज किए गए पेमेंट और खर्च पर आधारित है। ग्राहक की बाकी फीस इसमें शामिल नहीं है।'
              : 'Finance totals use recorded payments and expenses only. Unpaid customer fees are not included.'),
          ],
        ),
      ),
    );
      });
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.icon, required this.title, required this.value});
  final IconData icon;
  final String title;
  final String value;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon, color: const Color(0xFF475569), size: 28),
      title: Text(title),
      trailing: Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    ),
  );
}
