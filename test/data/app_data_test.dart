import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/app_data.dart';

void main() {
  group('WalkCustomer.copyWith', () {
    final customer = WalkCustomer(
      id: 'customer-1',
      name: 'Alex',
      phone: '',
      address: '',
      petName: 'Buddy',
      breed: '',
      age: 3,
      notes: '',
      fee: 500,
      days: const [1, 2, 3],
      time: '07:00',
      eveningTime: '19:00',
      durationMinutes: 30,
      active: true,
    );

    test('preserves evening schedule when another field changes', () {
      final updated = customer.copyWith(active: false);
      expect(updated.eveningTime, '19:00');
      expect(updated.active, isFalse);
    });

    test('allows evening schedule to be changed or cleared', () {
      expect(customer.copyWith(eveningTime: '20:00').eveningTime, '20:00');
      expect(customer.copyWith(eveningTime: '').eveningTime, isEmpty);
    });
  });
}
