import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';
import 'package:walk_manager_pro/data/walk_analytics_engine.dart';

WalkRecord walk({
  required String id,
  required DateTime startedAt,
  DateTime? finishedAt,
  String status = 'completed',
  bool unavailable = false,
  int duration = 0,
  double distance = 0,
  int pee = 0,
  int poop = 0,
  String customerId = 'customer-1',
}) => WalkRecord(
  id: id,
  customerId: customerId,
  customerName: 'Customer',
  petName: 'Dog',
  scheduledAt: startedAt,
  startedAt: startedAt,
  finishedAt: finishedAt,
  status: status,
  customerUnavailable: unavailable,
  durationSeconds: duration,
  distanceMeters: distance,
  peeCount: pee,
  poopCount: poop,
);

void main() {
  final day = DateTime(2026, 12, 4);

  test('completed walk filtering preserves existing report rules', () {
    final records = [
      walk(id: 'done', startedAt: day, finishedAt: day.add(const Duration(hours: 1))),
      walk(id: 'missed', startedAt: day, finishedAt: day, status: 'missed'),
      walk(id: 'unavailable', startedAt: day, finishedAt: day, unavailable: true),
      walk(id: 'unfinished', startedAt: day),
    ];

    expect(
      WalkAnalyticsEngine.completedWalks(records).map((item) => item.id),
      ['done'],
    );
  });

  test('customer range uses inclusive start and exclusive end, sorted as requested', () {
    final records = [
      walk(id: 'later', startedAt: day.add(const Duration(days: 1)), finishedAt: day),
      walk(id: 'start', startedAt: day, finishedAt: day),
      walk(id: 'before', startedAt: day.subtract(const Duration(seconds: 1)), finishedAt: day),
      walk(id: 'other-customer', startedAt: day, finishedAt: day, customerId: 'customer-2'),
    ];

    final selected = WalkAnalyticsEngine.customerCompletedWalks(
      records,
      customerId: 'customer-1',
      startInclusive: day,
      endExclusive: day.add(const Duration(days: 1)),
      ascending: true,
    );

    expect(selected.map((item) => item.id), ['start']);
  });

  test('summary and day/month counts aggregate reportable walks', () {
    final records = [
      walk(id: 'one', startedAt: day, finishedAt: day, duration: 120, distance: 350, pee: 1, poop: 2),
      walk(id: 'two', startedAt: day.add(const Duration(days: 2)), finishedAt: day, duration: 60, distance: 150, pee: 2, poop: 1),
      walk(id: 'missed', startedAt: day, finishedAt: day, status: 'missed', duration: 999),
    ];

    final summary = WalkAnalyticsEngine.summarize(records);
    expect(summary.completedWalks, 2);
    expect(summary.totalDurationSeconds, 180);
    expect(summary.totalDistanceMeters, 500);
    expect(summary.totalPeeCount, 3);
    expect(summary.totalPoopCount, 3);
    expect(WalkAnalyticsEngine.countOnDay(records, day), 1);
    expect(WalkAnalyticsEngine.countInMonth(records, day), 2);
  });
}
