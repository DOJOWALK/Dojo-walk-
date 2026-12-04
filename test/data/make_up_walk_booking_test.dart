import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';
import 'package:walk_manager_pro/data/walk_status_engine.dart';

void main() {
  group('make-up walks on their original booking', () {
    test('booking round-trips embedded make-up source and target dates', () {
      final target = DateTime(2026, 12, 6, 9, 30);
      final source = DateTime(2026, 12, 3, 7, 0);
      final booking = WalkBooking(
        id: 'booking-1',
        customerId: 'customer-1',
        billingPlan: 'monthly_once',
        startDate: DateTime(2026, 12, 1),
        fee: 1999,
        days: const [1, 2, 3, 4, 5, 6],
        time: '07:00',
        makeUpWalks: [
          {
            'scheduledAt': target.toIso8601String(),
            'sourceAt': source.toIso8601String(),
            'sourceWalkId': 'walk-17',
          },
        ],
      );

      final restored = WalkBooking.fromJson(booking.toJson());

      expect(restored.id, booking.id);
      expect(restored.billingPlan, 'monthly_once');
      expect(restored.fee, 1999);
      expect(restored.makeUpWalks, hasLength(1));
      expect(DateTime.parse(restored.makeUpWalks.single['scheduledAt'] as String), target);
      expect(DateTime.parse(restored.makeUpWalks.single['sourceAt'] as String), source);
      expect(restored.makeUpWalks.single['sourceWalkId'], 'walk-17');
    });

    test('walk record retains make-up label and source date after round-trip', () {
      final source = DateTime(2026, 12, 3, 7, 0);
      final record = WalkRecord(
        id: 'walk-18',
        customerId: 'customer-1',
        customerName: 'Customer',
        petName: 'Pet',
        bookingId: 'booking-1',
        scheduledAt: DateTime(2026, 12, 6, 9, 30),
        startedAt: DateTime(2026, 12, 6, 9, 31),
        isMakeUp: true,
        makeUpFor: source,
      );

      final restored = WalkRecord.fromJson(record.toJson());

      expect(restored.bookingId, 'booking-1');
      expect(restored.isMakeUp, isTrue);
      expect(restored.makeUpFor, source);
      expect(restored.copyWith(notes: 'done').isMakeUp, isTrue);
      expect(restored.copyWith(bookingId: 'booking-2').bookingId, 'booking-2');
    });
  });

  test('Sunday quota policy still allows two make-up walks only', () {
    expect(WalkStatusEngine.sundayMakeUpQuotaIssue(
      isSunday: true, existingForSourceBookingAndDay: 1,
    ), isNull);
    expect(WalkStatusEngine.sundayMakeUpQuotaIssue(
      isSunday: true, existingForSourceBookingAndDay: 2,
    ), 'sunday_makeup_limit_reached');
  });
}
