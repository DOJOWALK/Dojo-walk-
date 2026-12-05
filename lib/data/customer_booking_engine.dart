/// Pure validation and lifecycle guards for customer and booking writes.
abstract final class CustomerBookingEngine {
  static final RegExp _phone = RegExp(r'^\d{10}$');
  static final RegExp _pin = RegExp(r'^\d{6}$');
  static final RegExp _time = RegExp(r'^(\d{2}):(\d{2})$');

  static String? customerNameIssue(String name) =>
      name.trim().isEmpty ? 'customer_name_required' : null;

  static String? customerPhoneChangeIssue({
    required String first,
    required String confirmation,
    required String currentPhone,
  }) {
    final value = first.trim();
    if (!_phone.hasMatch(value) || value != confirmation.trim() ||
        value == currentPhone.trim()) {
      return 'customer_phone_change_invalid';
    }
    return null;
  }

  static String? customerAddressIssue({
    required String flat,
    required String society,
    required String area,
    required String city,
    required String pin,
  }) {
    if (flat.trim().isEmpty || society.trim().isEmpty ||
        area.trim().isEmpty || city.trim().isEmpty) {
      return 'customer_address_incomplete';
    }
    if (pin.trim().isNotEmpty && !_pin.hasMatch(pin.trim())) {
      return 'customer_pin_invalid';
    }
    return null;
  }

  static String? petProfileIssue({required String name, required String age}) {
    if (name.trim().isEmpty) return 'customer_pet_name_required';
    final value = int.tryParse(age.trim()) ?? 0;
    if (value < 0) return 'customer_pet_age_invalid';
    return null;
  }

  static String? customerValidationIssue({
    required String name,
    required String phone,
    required String flat,
    required String society,
    required String area,
    required String city,
    required String pin,
    required Iterable<String> petNames,
  }) {
    if (name.trim().isEmpty) return 'customer_name_required';
    if (!_phone.hasMatch(phone.trim())) return 'customer_phone_invalid';
    if (flat.trim().isEmpty || society.trim().isEmpty ||
        area.trim().isEmpty || city.trim().isEmpty) {
      return 'customer_address_incomplete';
    }
    if (pin.trim().isNotEmpty && !_pin.hasMatch(pin.trim())) {
      return 'customer_pin_invalid';
    }
    final names = petNames.map((value) => value.trim()).toList();
    if (names.isEmpty || names.any((value) => value.isEmpty)) {
      return 'customer_pet_name_required';
    }
    return null;
  }

  static void validateCustomer({
    required String name,
    required String phone,
    required String flat,
    required String society,
    required String area,
    required String city,
    required String pin,
    required Iterable<String> petNames,
  }) {
    final issue = customerValidationIssue(
      name: name, phone: phone, flat: flat, society: society,
      area: area, city: city, pin: pin, petNames: petNames,
    );
    if (issue == null) return;
    switch (issue) {
      case 'customer_name_required':
        throw ArgumentError('Customer name is required.');
      case 'customer_phone_invalid':
        throw ArgumentError('Enter a valid 10-digit mobile number.');
      case 'customer_address_incomplete':
        throw ArgumentError('Flat, society, area and city are required.');
      case 'customer_pin_invalid':
        throw ArgumentError('PIN Code must contain 6 digits.');
      default:
        throw ArgumentError('Every pet must have a name.');
    }
  }

  static String? bookingDaysIssue(List<int> days) {
    if (days.isEmpty) return 'booking_days_required';
    if (days.any((day) => day < 1 || day > 7) ||
        days.toSet().length != days.length) return 'booking_days_invalid';
    return null;
  }

  /// Uses the same session/custom-time precedence as booking persistence.
  static String? bookingTimeIssue({
    required String time,
    required String eveningTime,
    required String walkSession,
    List<String> customTimes = const [],
  }) {
    final requiredTimes = customTimes.isNotEmpty
        ? customTimes
        : walkSession == 'both'
            ? [time, eveningTime]
            : [time];
    if (requiredTimes.isEmpty ||
        requiredTimes.any((value) => !_isValidTime(value)) ||
        requiredTimes.toSet().length != requiredTimes.length) {
      return 'booking_time_invalid';
    }
    return null;
  }

  /// Stable issue codes for the customer/booking form. Parsing and policy
  /// stay here while the screen owns localized copy and presentation.
  static String? bookingFormValidationIssue({
    required String fee,
    required List<int> days,
    required String time,
    required String eveningTime,
    required String walkSession,
    required String age,
    required bool customAge,
    required String duration,
  }) {
    final feeValue = int.tryParse(fee.trim());
    if (fee.trim().isEmpty || feeValue == null || feeValue < 0) {
      return 'booking_fee_invalid';
    }
    final daysIssue = bookingDaysIssue(days);
    if (daysIssue != null) return daysIssue;
    final timeIssue = walkSession == 'evening'
        ? (_isValidTime(eveningTime) ? null : 'booking_time_invalid')
        : bookingTimeIssue(
            time: time, eveningTime: eveningTime, walkSession: walkSession,
          );
    if (timeIssue != null) return timeIssue;
    final ageValue = int.tryParse(age.trim().isEmpty ? '0' : age.trim());
    final durationValue = int.tryParse(
      duration.trim().isEmpty ? '30' : duration.trim(),
    );
    if ((customAge && age.trim().isEmpty) ||
        ageValue == null || ageValue < 0 ||
        durationValue == null || durationValue <= 0) {
      return 'booking_age_or_duration_invalid';
    }
    return null;
  }

  /// Preserves the payment checks used when creating a rejoining booking.
  /// The screen maps these stable codes to localized messages.
  static String? rejoiningBookingPaymentIssue({
    required String paymentStatus,
    required int received,
    required int fee,
    required bool temporary,
  }) {
    if (paymentStatus == 'paid' && !temporary && received != fee) {
      return 'rejoining_paid_amount_mismatch';
    }
    if (paymentStatus != 'pay_later' && received <= 0) {
      return 'rejoining_payment_amount_required';
    }
    return null;
  }

  static void validateBooking({
    required String customerId,
    required String bookingId,
    required int fee,
    required List<int> days,
    required String time,
    required String eveningTime,
    required String walkSession,
    required int durationMinutes,
    List<String> customTimes = const [],
  }) {
    if (customerId.trim().isEmpty || bookingId.trim().isEmpty) {
      throw ArgumentError('Customer and booking IDs are required.');
    }
    if (fee < 0) throw ArgumentError('Walk fee cannot be negative.');
    if (durationMinutes <= 0) {
      throw ArgumentError('Walk duration must be greater than zero.');
    }
    if (bookingDaysIssue(days) != null) {
      throw ArgumentError('Select valid, unique walk days.');
    }
    if (bookingTimeIssue(
      time: time, eveningTime: eveningTime,
      walkSession: walkSession, customTimes: customTimes,
    ) != null) {
      throw ArgumentError('Set a valid time for every selected walk session.');
    }
  }

  static bool _isValidTime(String value) {
    final match = _time.firstMatch(value.trim());
    if (match == null) return false;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  static void ensureNoActiveBookingForPet({
    required Iterable<({String bookingId, String customerId, String petId, bool isOpen})> existing,
    required String customerId,
    required String petId,
    required String candidateBookingId,
  }) {
    final conflict = existing.any((item) =>
        item.customerId == customerId &&
        item.bookingId != candidateBookingId &&
        item.isOpen &&
        item.petId == petId &&
        item.customerId.isNotEmpty &&
        item.petId.isNotEmpty);
    if (conflict) {
      throw StateError('इस डॉग की एक Active Booking पहले से मौजूद है।');
    }
  }
}
