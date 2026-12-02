import 'package:flutter/material.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';

class ScheduledWalkDetailsPage extends StatelessWidget {
  const ScheduledWalkDetailsPage({
    super.key,
    required this.customer,
    required this.at,
    this.start,
    this.walkAlreadyActive = false,
  });

  final WalkCustomer customer;
  final DateTime at;
  final void Function(WalkCustomer, DateTime)? start;
  final bool walkAlreadyActive;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final now = DateTime.now();
    final late = !now.isBefore(at.add(const Duration(minutes: 5)));
    final petName = customer.petName.isEmpty ? customer.name : customer.petName;
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'वॉक की जानकारी' : 'Walk details')),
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
                      label: Text(late ? (hi ? 'लेट' : 'Late') : (hi ? 'शेड्यूल्ड' : 'Scheduled')),
                      backgroundColor: late ? Colors.deepOrange.withOpacity(.12) : Colors.blue.withOpacity(.10),
                      labelStyle: TextStyle(color: late ? Colors.deepOrange : Colors.blue, fontWeight: FontWeight.w700),
                    ),
                  ]),
                  const Divider(height: 28),
                  _detail(context, hi ? 'तारीख और समय' : 'Date & time', formatDateTime(at)),
                  _detail(context, hi ? 'फोन' : 'Phone', customer.phone),
                  _detail(context, hi ? 'पता' : 'Address', customer.address),
                  _detail(context, hi ? 'अवधि' : 'Duration', '${customer.durationMinutes} min'),
                  _detail(context, hi ? 'फीस' : 'Fee', '₹${customer.fee}'),
                ],
              ),
            ),
          ),
          if (walkAlreadyActive)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                hi ? 'पहले चल रही वॉक पूरी करें। उसके बाद नई वॉक शुरू कर पाएँगे।' : 'Finish the active walk before starting a new one.',
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
              ),
            ),
          if (start != null) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF475569),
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
  }

  Widget _detail(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
      Expanded(child: Text(value.isEmpty ? '-' : value)),
    ]),
  );
}
