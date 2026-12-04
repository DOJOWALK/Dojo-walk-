/// Shared booking lifecycle policy used by UI and persistence boundaries.
abstract final class BookingLifecycleEngine {
  static const List<String> cancellationReasons = [
    'Time issue',
    'Customer unavailable',
    'Misbehaviour',
    'Price / budget issue',
    'Service no longer required',
    'Pet health issue',
    'Relocation',
    'Other',
  ];

  /// Stable policy codes used by persistence boundaries and UI adapters.
  static String? cancellationIssue(String value) {
    final reason = value.trim();
    if (reason.isEmpty) return 'cancellation_reason_required';
    if (cancellationReasons.contains(reason) && reason != 'Other') return null;
    if (reason.startsWith('Other: ') && reason.substring(7).trim().isNotEmpty) return null;
    return 'cancellation_reason_invalid';
  }

  /// Whether an open booking may enter its terminal cancelled state.
  static bool canCancel({required bool isOpen}) => isOpen;

  /// Replacement is only valid while the source booking is still open.
  static String? replacementIssue({required bool sourceBookingIsOpen}) =>
      sourceBookingIsOpen ? null : 'active_booking_not_found';

  /// Returns a canonical reason or throws when the reason is invalid.
  static String validateCancellationReason(String value) {
    final reason = value.trim();
    final issue = cancellationIssue(value);
    if (issue == 'cancellation_reason_required') {
      throw ArgumentError('Cancellation reason is required.');
    }
    if (cancellationReasons.contains(reason) && reason != 'Other') {
      return reason;
    }
    if (reason.startsWith('Other: ') && reason.substring(7).trim().isNotEmpty) {
      return 'Other: ${reason.substring(7).trim()}';
    }
    throw ArgumentError('Choose a valid cancellation reason.');
  }
}
