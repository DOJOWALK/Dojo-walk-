/// Pure validation and lifecycle guards for customer and booking writes.
abstract final class CustomerBookingEngine {
  static final RegExp _phone = RegExp(r'^\\d{10}$');
  static final RegExp _pin = RegExp(r'^\\d{6}$');
  static final RegExp _time = RegExp(r'^(\\d{2}):(\\d{2})$');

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
    if (name.trim().isEmpty) throw ArgumentError('Customer name is required.');
    if (!_phone.hasMatch(phone.trim())) {
      throw ArgumentError('Enter a valid 10-digit mobile number.');
    }
    if (flat.trim().isEmpty || society.trim().isEmpty ||
        area.trim().isEmpty || city.trim().isEmpty) {
      throw ArgumentError('Flat, society, area and city are required.');
    }
    if (pin.trim().isNotEmpty && !_pin.hasMatch(pin.trim())) {
      throw ArgumentError('PIN Code must contain 6 digits.');
    }
    final names = petNames.map((value) => value.trim()).toList();
    if (names.isEmpty || names.any((value) => value.isEmpty)) {
      throw ArgumentError('Every pet must have a name.');
    }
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
    if (days.isEmpty || days.any((day) => day < 1 || day > 7) ||
        days.toSet().length != days.length) {
      throw ArgumentError('Select valid, unique walk days.');
    }
    final requiredTimes = customTimes.isNotEmpty
        ? customTimes
        : walkSession == 'both'
            ? [time, eveningTime]
            : [time];
    if (requiredTimes.isEmpty || requiredTimes.any((value) => !_isValidTime(value))) {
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
