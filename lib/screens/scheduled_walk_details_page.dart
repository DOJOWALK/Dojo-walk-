import 'package:flutter/material.dart';
import '../data/app_data.dart';
import 'walk_details_page.dart';

/// Backwards-compatible route wrapper. All scheduled and completed walk
/// details are rendered by the shared WalkDetailsPage.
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

  @override
  Widget build(BuildContext context) => WalkDetailsPage.scheduled(
    customer: customer,
    at: at,
    data: data,
    start: start,
  );
}
