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

  /// Returns a canonical reason or throws when the reason is invalid.
  static String validateCancellationReason(String value) {
    final reason = value.trim();
    if (reason.isEmpty) {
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
