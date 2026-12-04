import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/booking_lifecycle_engine.dart';

void main() {
  group('BookingLifecycleEngine', () {
    test('exposes canonical cancellation and transition policy', () {
      expect(BookingLifecycleEngine.cancellationIssue('  '), 'cancellation_reason_required');
      expect(BookingLifecycleEngine.cancellationIssue('No reason'), 'cancellation_reason_invalid');
      expect(BookingLifecycleEngine.cancellationIssue('Other: Details'), isNull);
      expect(BookingLifecycleEngine.canCancel(isOpen: true), isTrue);
      expect(BookingLifecycleEngine.canCancel(isOpen: false), isFalse);
      expect(BookingLifecycleEngine.replacementIssue(sourceBookingIsOpen: true), isNull);
      expect(BookingLifecycleEngine.replacementIssue(sourceBookingIsOpen: false), 'active_booking_not_found');
    });

    test('accepts a predefined cancellation reason', () {
      expect(
        BookingLifecycleEngine.validateCancellationReason('Time issue'),
        'Time issue',
      );
    });

    test('requires a description for Other', () {
      expect(
        BookingLifecycleEngine.validateCancellationReason('Other: Family moved'),
        'Other: Family moved',
      );
      expect(
        () => BookingLifecycleEngine.validateCancellationReason('Other: '),
        throwsArgumentError,
      );
    });

    test('rejects blank and unsupported cancellation reasons', () {
      expect(
        () => BookingLifecycleEngine.validateCancellationReason('  '),
        throwsArgumentError,
      );
      expect(
        () => BookingLifecycleEngine.validateCancellationReason('No reason'),
        throwsArgumentError,
      );
    });
  });
}
