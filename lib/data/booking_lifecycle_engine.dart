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

  /// Validates the cancellation form before a reason is composed for storage.
  static String? cancellationFormIssue({
    String? selectedReason,
    String? otherDetails,
  }) {
    final reason = selectedReason?.trim() ?? '';
    if (reason.isEmpty) return 'cancellation_reason_required';
    if (!cancellationReasons.contains(reason)) return 'cancellation_reason_invalid';
    if (reason == 'Other' && (otherDetails?.trim().isEmpty ?? true)) {
      return 'cancellation_other_details_required';
    }
    return null;
  }

  /// Combines the selected reason and optional details into the stored value.
  static String cancellationFormValue({
    required String selectedReason,
    String? otherDetails,
  }) {
    final issue = cancellationFormIssue(
      selectedReason: selectedReason,
      otherDetails: otherDetails,
    );
    if (issue != null) {
      throw ArgumentError('Choose a valid cancellation reason and provide details for Other.');
    }
    return selectedReason == 'Other'
        ? 'Other: ${otherDetails!.trim()}'
        : selectedReason.trim();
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
