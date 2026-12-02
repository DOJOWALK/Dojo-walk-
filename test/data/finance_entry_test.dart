import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/finance_data.dart';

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
      expect(restored.date, entry.date);
    });
  });
}
