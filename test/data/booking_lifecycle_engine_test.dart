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

    test('validates cancellation form selection and Other details', () {
      expect(
        BookingLifecycleEngine.cancellationFormIssue(),
        'cancellation_reason_required',
      );
      expect(
        BookingLifecycleEngine.cancellationFormIssue(selectedReason: 'Other'),
        'cancellation_other_details_required',
      );
      expect(
        BookingLifecycleEngine.cancellationFormIssue(
          selectedReason: 'Other',
          otherDetails: '  ',
        ),
        'cancellation_other_details_required',
      );
      expect(
        BookingLifecycleEngine.cancellationFormIssue(
          selectedReason: 'Other',
          otherDetails: 'Family moved',
        ),
        isNull,
      );
      expect(
        BookingLifecycleEngine.cancellationFormIssue(selectedReason: 'Time issue'),
        isNull,
      );
      expect(
        BookingLifecycleEngine.cancellationFormValue(
          selectedReason: 'Other',
          otherDetails: ' Family moved ',
        ),
        'Other: Family moved',
      );
      expect(
        BookingLifecycleEngine.cancellationFormValue(selectedReason: 'Time issue'),
        'Time issue',
      );
      expect(
        () => BookingLifecycleEngine.cancellationFormValue(selectedReason: 'Other'),
        throwsArgumentError,
      );
    });

    test('validates upgrade plans and derives canonical plan values', () {
      expect(
        BookingLifecycleEngine.upgradePlanIssue(
          currentPlan: 'monthly_both',
          selectedPlan: 'monthly_both',
        ),
        'booking_upgrade_plan_unchanged',
      );
      expect(
        BookingLifecycleEngine.upgradePlanIssue(
          currentPlan: 'monthly_both',
          selectedPlan: 'unknown',
        ),
        'booking_upgrade_plan_invalid',
      );
      expect(
        BookingLifecycleEngine.upgradePlanIssue(
          currentPlan: 'monthly_both',
          selectedPlan: 'temporary',
        ),
        isNull,
      );
      expect(BookingLifecycleEngine.upgradePlanFee('monthly_both'), 2999);
      expect(BookingLifecycleEngine.upgradePlanFee('monthly_once'), 1999);
      expect(BookingLifecycleEngine.upgradePlanFee('temporary'), 75);
      expect(BookingLifecycleEngine.monthlyPlanPrice('monthly_once'), 1999);
      expect(BookingLifecycleEngine.monthlyPlanPrice('monthly_both'), 2999);
      expect(BookingLifecycleEngine.monthlyPlanPrice('monthly_triple'), 3999);
      expect(BookingLifecycleEngine.monthlyPlanPrice('monthly_quad'), 4999);
      expect(BookingLifecycleEngine.monthlyPlanWalksPerDay('monthly_once'), 1);
      expect(BookingLifecycleEngine.monthlyPlanWalksPerDay('monthly_both'), 2);
      expect(BookingLifecycleEngine.monthlyPlanWalksPerDay('monthly_triple'), 3);
      expect(BookingLifecycleEngine.monthlyPlanWalksPerDay('monthly_quad'), 4);
      expect(BookingLifecycleEngine.upgradePlanFee('monthly_triple'), 3999);
      expect(BookingLifecycleEngine.upgradePlanFee('monthly_quad'), 4999);
      expect(
        BookingLifecycleEngine.upgradePlanIssue(
          currentPlan: 'monthly_once', selectedPlan: 'monthly_triple',
        ),
        isNull,
      );
      expect(
        BookingLifecycleEngine.upgradePlanIssue(
          currentPlan: 'monthly_once', selectedPlan: 'monthly_quad',
        ),
        isNull,
      );
      expect(BookingLifecycleEngine.upgradePlanSession('monthly_triple', 'morning'), 'both');
      expect(BookingLifecycleEngine.upgradePlanSession('monthly_quad', 'evening'), 'both');
      expect(BookingLifecycleEngine.upgradePlanMonthlyCharge('temporary'), 0);
      expect(BookingLifecycleEngine.upgradePlanMonthlyCharge('monthly_once'), 1999);
      expect(BookingLifecycleEngine.upgradePlanSession('monthly_both', 'morning'), 'both');
      expect(BookingLifecycleEngine.upgradePlanSession('monthly_once', 'evening'), 'evening');
      expect(BookingLifecycleEngine.upgradePlanSession('monthly_once', 'both'), 'morning');
      expect(BookingLifecycleEngine.upgradePlanSession('temporary', 'evening'), 'evening');
      expect(
        () => BookingLifecycleEngine.upgradePlanFee('unknown'),
        throwsArgumentError,
      );
    });

    test('requires a distinct unused replacement booking for the same customer', () {
      String? issue({
        String source = 'booking-old',
        String replacement = 'booking-new',
        bool sameCustomer = true,
        bool idExists = false,
      }) => BookingLifecycleEngine.replacementIdentityIssue(
        sourceBookingId: source,
        replacementBookingId: replacement,
        sameCustomer: sameCustomer,
        replacementIdAlreadyExists: idExists,
      );

      expect(issue(), isNull);
      expect(issue(replacement: ''), 'replacement_booking_id_required');
      expect(issue(replacement: 'booking-old'), 'replacement_booking_id_must_change');
      expect(issue(sameCustomer: false), 'replacement_booking_customer_mismatch');
      expect(issue(idExists: true), 'replacement_booking_id_already_exists');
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
