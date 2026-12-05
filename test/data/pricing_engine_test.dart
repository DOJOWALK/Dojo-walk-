import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/data/pricing_engine.dart';

void main() {
  group('PricingEngine published plan defaults', () {
    test('exposes the four monthly and temporary published prices', () {
      expect(PricingEngine.monthlyPublishedPrice('monthly_single'), 1999);
      expect(PricingEngine.monthlyPublishedPrice('monthly_double'), 2999);
      expect(PricingEngine.monthlyPublishedPrice('monthly_triple'), 3999);
      expect(PricingEngine.monthlyPublishedPrice('monthly_quad'), 4999);
      expect(PricingEngine.monthlyPublishedPrice('monthly_once'), 1999);
      expect(PricingEngine.monthlyPublishedPrice('monthly_both'), 2999);
      expect(PricingEngine.temporaryDailyPrice('temporary_single'), 99);
      expect(PricingEngine.temporaryDailyPrice('temporary_double'), 180);
      expect(PricingEngine.temporaryDailyPrice('temporary_triple'), 270);
      expect(PricingEngine.temporaryDailyPrice('temporary_quad'), 360);
    });

    test('rejects unknown plan IDs', () {
      expect(() => PricingEngine.monthlyPublishedPrice('unknown'), throwsArgumentError);
      expect(() => PricingEngine.temporaryDailyPrice('unknown'), throwsArgumentError);
    });
  });

  test('calculates standard daily value and monthly bill line items', () {
    expect(PricingEngine.standardDailyValue(walksPerDay: 2), 200);
    expect(PricingEngine.standardDailyValue(walksPerDay: 4, rate: 125), 500);
    expect(
      PricingEngine.monthlyBill(
        planId: 'monthly_double',
        sundayAddon: 400,
        discount: 200,
      ),
      {'planPrice': 2999, 'sundayAddon': 400, 'discount': 200, 'finalBill': 3199},
    );
    expect(
      PricingEngine.monthlyBill(
        planId: 'monthly_quad',
        publishedPrice: 4999,
        discount: 500,
      )['finalBill'],
      4499,
    );
  });

  test('calculates fixed and percentage discounts with caps', () {
    expect(PricingEngine.discountAmount(
      originalAmount: 200, percentageBasisPoints: 1000,
    ), 20);
    expect(PricingEngine.discountAmount(
      originalAmount: 200, fixedAmount: 50,
    ), 50);
    expect(PricingEngine.discountAmount(
      originalAmount: 1000, percentageBasisPoints: 2500, maximumDiscount: 200,
    ), 200);
    expect(PricingEngine.discountAmount(
      originalAmount: 100, fixedAmount: 500,
    ), 100);
    expect(() => PricingEngine.discountAmount(
      originalAmount: 100, percentageBasisPoints: 10001,
    ), throwsArgumentError);
  });

  test('temporary billable days retain Sundays and deduplicate holiday dates', () {
    // 1-7 December 2026 contains Sunday 6 December.
    expect(PricingEngine.temporaryBillableDays(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 7),
    ), 7);
    expect(PricingEngine.temporaryBillableDays(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 7),
      additionalHolidays: [
        DateTime(2026, 12, 3),
        DateTime(2026, 12, 3, 18),
        DateTime(2026, 12, 6),
      ],
    ), 5);
    expect(PricingEngine.temporaryBill(
      billableDays: 28,
      planId: 'temporary_double',
    ), 5040);
    expect(PricingEngine.temporaryBill(
      billableDays: 28,
      planId: 'temporary_double',
      discount: 200,
    ), 4840);
    expect(() => PricingEngine.temporaryBillableDays(
      startDate: DateTime(2026, 12, 8),
      endDate: DateTime(2026, 12, 7),
    ), throwsArgumentError);
  });

  test('billing cycle stays anchored to original joining day', () {
    expect(PricingEngine.nextBillingDate(
      joiningDate: DateTime(2026, 12, 5),
      afterDate: DateTime(2026, 12, 5),
    ), DateTime(2027, 1, 5));
    expect(PricingEngine.nextBillingDate(
      joiningDate: DateTime(2026, 1, 31),
      afterDate: DateTime(2026, 1, 31),
    ), DateTime(2026, 2, 28));
    expect(PricingEngine.nextBillingDate(
      joiningDate: DateTime(2026, 1, 31),
      afterDate: DateTime(2026, 2, 28),
    ), DateTime(2026, 3, 31));
  });

  test('keeps billing status and payment status as separate domains', () {
    expect(PricingEngine.isValidBillingStatus('generated'), isTrue);
    expect(PricingEngine.isValidBillingStatus('partially_paid'), isTrue);
    expect(PricingEngine.isValidPaymentStatus('unpaid'), isTrue);
    expect(PricingEngine.isValidPaymentStatus('generated'), isFalse);
    expect(PricingEngine.paymentStatusFor(
      billAmount: 3199, receivedAmount: 0,
    ), 'unpaid');
    expect(PricingEngine.paymentStatusFor(
      billAmount: 3199, receivedAmount: 1000,
    ), 'partially_paid');
    expect(PricingEngine.paymentStatusFor(
      billAmount: 3199, receivedAmount: 3199,
    ), 'paid');
    expect(PricingEngine.paymentStatusFor(
      billAmount: 3199, receivedAmount: 3300,
    ), 'overpaid_review');
    expect(PricingEngine.paymentStatusFor(
      billAmount: 3199, receivedAmount: 3199, refundedAmount: 500,
    ), 'partially_refunded');
    expect(PricingEngine.paymentStatusFor(
      billAmount: 3199, receivedAmount: 3199, refundedAmount: 3199,
    ), 'refunded');
  });
}
