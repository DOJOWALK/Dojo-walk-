import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/customer_booking_engine.dart';

void main() {
  group('CustomerBookingEngine', () {
    test('returns stable issue codes for customer form validation', () {
      String? issue({
        String name = 'Asha',
        String phone = '9876543210',
        String flat = 'A-101',
        String society = 'Green Homes',
        String area = 'Sector 1',
        String city = 'Noida',
        String pin = '201301',
        List<String> pets = const ['Bruno'],
      }) => CustomerBookingEngine.customerValidationIssue(
        name: name, phone: phone, flat: flat, society: society,
        area: area, city: city, pin: pin, petNames: pets,
      );

      expect(issue(name: ''), 'customer_name_required');
      expect(issue(phone: '123'), 'customer_phone_invalid');
      expect(issue(area: ''), 'customer_address_incomplete');
      expect(issue(pin: '12'), 'customer_pin_invalid');
      expect(issue(pets: ['']), 'customer_pet_name_required');
      expect(issue(), isNull);
    });

    test('accepts a complete customer and pet profile', () {
      expect(
        () => CustomerBookingEngine.validateCustomer(
          name: 'Asha',
          phone: '9876543210',
          flat: 'A-101',
          society: 'Green Homes',
          area: 'Sector 1',
          city: 'Noida',
          pin: '201301',
          petNames: ['Bruno', 'Milo'],
        ),
        returnsNormally,
      );
    });

    test('rejects invalid customer contact and incomplete pet details', () {
      expect(
        () => CustomerBookingEngine.validateCustomer(
          name: 'Asha', phone: '123', flat: 'A-101', society: 'Green Homes',
          area: 'Sector 1', city: 'Noida', pin: '', petNames: ['Bruno'],
        ),
        throwsArgumentError,
      );
      expect(
        () => CustomerBookingEngine.validateCustomer(
          name: 'Asha', phone: '9876543210', flat: 'A-101', society: 'Green Homes',
          area: 'Sector 1', city: 'Noida', pin: '', petNames: [''],
        ),
        throwsArgumentError,
      );
    });

    test('validates booking schedule, fee and duration', () {
      expect(
        () => CustomerBookingEngine.validateBooking(
          customerId: 'c1', bookingId: 'b1', fee: 0, days: [1, 3],
          time: '07:00', eveningTime: '', walkSession: 'morning',
          durationMinutes: 30,
        ),
        returnsNormally,
      );
      expect(
        () => CustomerBookingEngine.validateBooking(
          customerId: 'c1', bookingId: 'b1', fee: 500, days: [1, 1],
          time: '07:00', eveningTime: '', walkSession: 'morning',
          durationMinutes: 30,
        ),
        throwsArgumentError,
      );
      expect(
        () => CustomerBookingEngine.validateBooking(
          customerId: 'c1', bookingId: 'b1', fee: 500, days: [1],
          time: '07:00', eveningTime: '', walkSession: 'both',
          durationMinutes: 30,
        ),
        throwsArgumentError,
      );
    });

    test('prevents overlapping active booking for same pet but ignores itself', () {
      final existing = [
        (bookingId: 'b1', customerId: 'c1', petId: 'p1', isOpen: true),
      ];
      expect(
        () => CustomerBookingEngine.ensureNoActiveBookingForPet(
          existing: existing, customerId: 'c1', petId: 'p1',
          candidateBookingId: 'b2',
        ),
        throwsStateError,
      );
      expect(
        () => CustomerBookingEngine.ensureNoActiveBookingForPet(
          existing: existing, customerId: 'c1', petId: 'p1',
          candidateBookingId: 'b1',
        ),
        returnsNormally,
      );
      expect(
        () => CustomerBookingEngine.ensureNoActiveBookingForPet(
          existing: existing, customerId: 'c1', petId: 'p2',
          candidateBookingId: 'b2',
        ),
        returnsNormally,
      );
    });
  });
}
