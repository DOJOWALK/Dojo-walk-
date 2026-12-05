import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/customer_booking_engine.dart';

void main() {
  group('CustomerBookingEngine', () {
    test('returns stable customer profile edit validation issue codes', () {
      expect(CustomerBookingEngine.customerNameIssue('  '), 'customer_name_required');
      expect(
        CustomerBookingEngine.customerPhoneChangeIssue(
          first: '987654321', confirmation: '987654321', currentPhone: '9999999999',
        ),
        'customer_phone_change_invalid',
      );
      expect(
        CustomerBookingEngine.customerPhoneChangeIssue(
          first: '9876543210', confirmation: '9876543210', currentPhone: '9876543210',
        ),
        'customer_phone_change_invalid',
      );
      expect(
        CustomerBookingEngine.customerPhoneChangeIssue(
          first: '9876543210', confirmation: '9876543210', currentPhone: '9999999999',
        ),
        isNull,
      );
      expect(
        CustomerBookingEngine.customerAddressIssue(
          flat: '', society: 'Green Homes', area: 'Sector 1', city: 'Noida', pin: '',
        ),
        'customer_address_incomplete',
      );
      expect(
        CustomerBookingEngine.customerAddressIssue(
          flat: 'A-1', society: 'Green Homes', area: 'Sector 1', city: 'Noida', pin: '123',
        ),
        'customer_pin_invalid',
      );
      expect(
        CustomerBookingEngine.customerAddressIssue(
          flat: 'A-1', society: 'Green Homes', area: 'Sector 1', city: 'Noida', pin: '201301',
        ),
        isNull,
      );
      expect(CustomerBookingEngine.petProfileIssue(name: '', age: '2'), 'customer_pet_name_required');
      expect(CustomerBookingEngine.petProfileIssue(name: 'Bruno', age: '-1'), 'customer_pet_age_invalid');
      expect(CustomerBookingEngine.petProfileIssue(name: 'Bruno', age: 'x'), isNull);
      expect(CustomerBookingEngine.petProfileIssue(name: 'Bruno', age: '0'), isNull);
    });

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

    test('central booking day policy rejects empty, invalid and duplicate days', () {
      expect(CustomerBookingEngine.bookingDaysIssue([]), 'booking_days_required');
      expect(CustomerBookingEngine.bookingDaysIssue([0]), 'booking_days_invalid');
      expect(CustomerBookingEngine.bookingDaysIssue([1, 1]), 'booking_days_invalid');
      expect(CustomerBookingEngine.bookingDaysIssue([1, 7]), isNull);
    });

    test('shares booking time validation with the save boundary', () {
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: '07:00', eveningTime: '18:00', walkSession: 'both',
        ),
        isNull,
      );
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: '25:00', eveningTime: '18:00', walkSession: 'both',
        ),
        'booking_time_invalid',
      );
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: '07:00', eveningTime: '18:99', walkSession: 'both',
        ),
        'booking_time_invalid',
      );
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: 'invalid', eveningTime: 'invalid', walkSession: 'morning',
          customTimes: ['06:30', '18:30'],
        ),
        isNull,
      );
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: '07:00', eveningTime: '18:00', walkSession: 'morning',
          customTimes: ['25:00'],
        ),
        'booking_time_invalid',
      );
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: '07:00', eveningTime: '18:00', walkSession: 'morning',
          customTimes: ['07:00', '07:00', '13:00'],
        ),
        'booking_time_invalid',
      );
      expect(
        CustomerBookingEngine.bookingTimeIssue(
          time: 'invalid', eveningTime: 'invalid', walkSession: 'morning',
          customTimes: ['06:30', '12:00', '18:30', '21:00'],
        ),
        isNull,
      );
    });

    test('returns stable booking form issue codes', () {
      String? issue({
        String fee = '500',
        List<int> days = const [1, 3],
        String time = '07:00',
        String eveningTime = '18:00',
        String session = 'both',
        String age = '4',
        bool customAge = false,
        String duration = '30',
      }) => CustomerBookingEngine.bookingFormValidationIssue(
        fee: fee, days: days, time: time, eveningTime: eveningTime,
        walkSession: session, age: age, customAge: customAge,
        duration: duration,
      );

      expect(issue(fee: 'x'), 'booking_fee_invalid');
      expect(issue(days: []), 'booking_days_required');
      expect(issue(days: [1, 1]), 'booking_days_invalid');
      expect(issue(time: '25:00'), 'booking_time_invalid');
      expect(issue(session: 'evening', eveningTime: 'x'), 'booking_time_invalid');
      expect(issue(age: '', customAge: true), 'booking_age_or_duration_invalid');
      expect(issue(duration: '0'), 'booking_age_or_duration_invalid');
      expect(issue(), isNull);
    });

    test('returns stable rejoining booking payment issue codes', () {
      String? issue({
        String status = 'pay_later',
        int received = 0,
        int fee = 2999,
        bool temporary = false,
      }) => CustomerBookingEngine.rejoiningBookingPaymentIssue(
        paymentStatus: status, received: received, fee: fee,
        temporary: temporary,
      );

      expect(issue(status: 'paid', received: 1000), 'rejoining_paid_amount_mismatch');
      expect(issue(status: 'advance'), 'rejoining_payment_amount_required');
      expect(issue(status: 'paid', received: 75, fee: 75, temporary: true), isNull);
      expect(issue(status: 'paid', received: 2999), isNull);
      expect(issue(), isNull);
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
