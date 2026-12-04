import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/booking_lifecycle_engine.dart';

void main() {
  group('BookingLifecycleEngine', () {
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
