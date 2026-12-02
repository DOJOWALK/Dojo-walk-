import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  group('WalkRecord', () {
    final started = DateTime(2026, 12, 1, 7, 30);
    final finished = DateTime(2026, 12, 1, 8, 5);
    final record = WalkRecord(
      id: 'walk-1',
      customerId: 'customer-1',
      customerName: 'Alex',
      petName: 'Buddy',
      scheduledAt: DateTime(2026, 12, 1, 7),
      startedAt: started,
      finishedAt: finished,
      durationSeconds: 2100,
      distanceMeters: 1250.5,
      peeCount: 2,
      poopCount: 1,
      notes: 'Friendly walk',
      route: const [
        {'lat': 28.6, 'lon': 77.3, 'accuracy': 8.0},
        {'lat': 28.601, 'lon': 77.301, 'accuracy': 6.0},
      ],
    );

    test('JSON round-trip retains walk details and GPS route', () {
      final restored = WalkRecord.fromJson(record.toJson());

      expect(restored.id, record.id);
      expect(restored.customerId, record.customerId);
      expect(restored.scheduledAt, record.scheduledAt);
      expect(restored.startedAt, record.startedAt);
      expect(restored.finishedAt, record.finishedAt);
      expect(restored.durationSeconds, record.durationSeconds);
      expect(restored.distanceMeters, record.distanceMeters);
      expect(restored.peeCount, 2);
      expect(restored.poopCount, 1);
      expect(restored.notes, record.notes);
      expect(restored.route, record.route);
    });

    test('copyWith notes update preserves route and timing', () {
      final updated = record.copyWith(notes: 'Water break');

      expect(updated.notes, 'Water break');
      expect(updated.route, record.route);
      expect(updated.startedAt, started);
      expect(updated.finishedAt, finished);
      expect(updated.distanceMeters, record.distanceMeters);
    });
  });
}
