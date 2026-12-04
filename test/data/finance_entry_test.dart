import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/finance_data.dart';
import 'package:walk_manager_pro/utils/business_time.dart';

void main() {
  group('FinanceEntry', () {
    test('JSON round-trip retains booking and payment details', () {
      final entry = FinanceEntry(
        id: 'payment-1',
        title: 'Buddy',
        amount: 750,
        date: DateTime(2026, 12, 2, 9, 30),
        note: 'Monthly advance',
        customerId: 'customer-1',
        bookingId: 'booking-1',
        paymentMethod: 'upi',
        paymentStatus: 'advance',
      );

      final restored = FinanceEntry.fromJson(entry.toJson());

      expect(restored.id, entry.id);
      expect(restored.amount, 750);
      expect(restored.customerId, 'customer-1');
      expect(restored.bookingId, 'booking-1');
      expect(restored.paymentMethod, 'upi');
      expect(restored.paymentStatus, 'advance');
      expect(restored.date.year, entry.date.year);
      expect(restored.date.month, entry.date.month);
      expect(restored.date.day, entry.date.day);
      expect(restored.date.hour, entry.date.hour);
      expect(restored.date.minute, entry.date.minute);
    });

    test('audit timestamps survive JSON round trip and withAudit', () {
      final created = BusinessTime.at(2026, 12, 1, 8);
      final updated = BusinessTime.at(2026, 12, 4, 11);
      final entry = FinanceEntry(
        id: 'payment-audit',
        title: 'Buddy',
        amount: 500,
        date: BusinessTime.at(2026, 12, 4, 9),
        createdAt: created,
        updatedAt: updated,
      );
      final restored = FinanceEntry.fromJson(entry.toJson());
      expect(restored.createdAt, created);
      expect(restored.updatedAt, updated);

      final newlyAudited = FinanceEntry(
        id: 'payment-new',
        title: 'Buddy',
        amount: 250,
        date: BusinessTime.at(2026, 12, 4),
      ).withAudit(updated);
      expect(newlyAudited.createdAt, updated);
      expect(newlyAudited.updatedAt, updated);
    });
  });
}
