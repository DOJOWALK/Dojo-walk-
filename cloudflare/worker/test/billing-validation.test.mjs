import test from "node:test";
import assert from "node:assert/strict";
import {
  validatePricingVersion,
  validateBillRecord,
  validateBillingPayment,
  validateBillingAdjustment,
  validateCoupon,
} from "../src/billing-validation.mjs";

const pricing = () => ({
  id: "price-v1", pricingScope: "monthly", versionNumber: 1,
  status: "published", effectiveAt: "2026-12-01T00:00:00+05:30",
  appliesTo: { customers: "new_only" },
  payload: { plans: [{ id: "monthly_double", price: 2999 }] },
});
const bill = () => ({
  id: "bill-1", customerId: "customer-1", invoiceNumber: "DW-2026-001",
  billingPeriodStart: "2026-12-05", billingPeriodEnd: "2027-01-04",
  invoiceDate: "2026-12-05", dueDate: "2026-12-10",
  billingStatus: "generated", paymentStatus: "partially_paid",
  originalAmount: 2999, sundayAddonAmount: 400, discountAmount: 200,
  finalAmount: 3199, receivedAmount: 1000, outstandingAmount: 2199,
  pricingVersionId: "price-v1", payload: { plan: "monthly_double" },
});
const payment = () => ({
  id: "payment-1", billId: "bill-1", customerId: "customer-1",
  amount: 2000, paymentMethod: "cash_upi", cashAmount: 1000,
  upiAmount: 1000, paidAt: "2026-12-05T12:00:00+05:30",
  idempotencyKey: "payment-request-1", payload: { note: "advance" },
});

test("validates a published pricing version and rejects unsupported scopes", () => {
  assert.equal(validatePricingVersion(pricing()).versionNumber, 1);
  assert.throws(() => validatePricingVersion({ ...pricing(), pricingScope: "unknown" }), /Unsupported pricing scope/);
  assert.throws(() => validatePricingVersion({ ...pricing(), versionNumber: 0 }), /Invalid pricing version number/);
});

test("validates reconciled bills without conflating billing and payment status", () => {
  const result = validateBillRecord(bill());
  assert.equal(result.finalAmount, 3199);
  assert.equal(result.billingStatus, "generated");
  assert.equal(result.paymentStatus, "partially_paid");
  assert.throws(() => validateBillRecord({ ...bill(), finalAmount: 3000 }), /Bill totals do not reconcile/);
  assert.throws(() => validateBillRecord({ ...bill(), outstandingAmount: 2000 }), /Bill outstanding amount does not reconcile/);
  assert.throws(() => validateBillRecord({ ...bill(), paymentStatus: "generated" }), /Unsupported payment status/);
  assert.throws(() => validateBillRecord({ ...bill(), billingPeriodEnd: "2026-12-01" }), /Invalid billing period/);
  assert.throws(() => validateBillRecord({ ...bill(), receivedAmount: 1.5 }), /Invalid received amount/);
});

test("validates cash, UPI and split payments as immutable transaction inputs", () => {
  assert.equal(validateBillingPayment(payment()).cash + validateBillingPayment(payment()).upi, 2000);
  assert.equal(validateBillingPayment({
    ...payment(), paymentMethod: "cash", amount: 500, cashAmount: 500, upiAmount: 0,
  }).method, "cash");
  assert.equal(validateBillingPayment({
    ...payment(), paymentMethod: "upi", amount: 500, cashAmount: 0, upiAmount: 500,
  }).method, "upi");
  assert.throws(() => validateBillingPayment({
    ...payment(), paymentMethod: "cash_upi", cashAmount: 900, upiAmount: 900,
  }), /Cash and UPI split does not reconcile/);
  assert.throws(() => validateBillingPayment({
    ...payment(), paymentMethod: "cash", cashAmount: 0, upiAmount: 2000,
  }), /Cash payment split does not reconcile/);
  assert.throws(() => validateBillingPayment({
    ...payment(), amount: Number.MAX_SAFE_INTEGER + 1,
  }), /Invalid payment amount/);
});

test("requires a reason and idempotency key for adjustments", () => {
  assert.equal(validateBillingAdjustment({
    id: "adjust-1", billId: "bill-1", adjustmentType: "refund",
    amount: 100, reason: "Customer refund", idempotencyKey: "refund-1",
    payload: { method: "upi" },
  }).type, "refund");
  assert.throws(() => validateBillingAdjustment({
    id: "adjust-2", billId: "bill-1", adjustmentType: "refund",
    amount: 100, reason: " ", idempotencyKey: "refund-2", payload: {},
  }), /Invalid adjustment reason/);
});

test("validates coupon limits, expiry and percentage bounds", () => {
  const coupon = {
    id: "coupon-1", code: " welcome10 ", discountType: "percentage",
    discountValue: 1000, maximumDiscount: 300, minimumBill: 500,
    startsAt: "2026-12-01T00:00:00+05:30", expiresAt: "2027-01-01T00:00:00+05:30",
    usageLimit: 100, perCustomerLimit: 1, status: "active",
    eligibility: { bookingTypes: ["temporary"] },
  };
  assert.equal(validateCoupon(coupon).code, "WELCOME10");
  assert.throws(() => validateCoupon({ ...coupon, discountValue: 10001 }), /Coupon percentage exceeds 100%/);
  assert.throws(() => validateCoupon({ ...coupon, expiresAt: "2026-11-30T00:00:00Z" }), /Coupon expiry precedes start/);
});

test("validates adjusted balances and full or partial refunds without rewriting invoice totals", () => {
  const partialRefund = validateBillRecord({
    ...bill(),
    refundedAmount: 200,
    adjustmentDelta: 0,
    outstandingAmount: 2399,
  });
  assert.equal(partialRefund.finalAmount, 3199);
  assert.equal(partialRefund.outstanding, 2399);
  const credited = validateBillRecord({
    ...bill(),
    adjustmentDelta: 200,
    outstandingAmount: 1999,
  });
  assert.equal(credited.finalAmount, 3199);
  assert.equal(credited.outstanding, 1999);
  const fullyRefunded = validateBillRecord({
    ...bill(),
    refundedAmount: 3199,
    adjustmentDelta: 0,
    outstandingAmount: 0,
  });
  assert.equal(fullyRefunded.outstanding, 0);
  assert.throws(() => validateBillRecord({
    ...bill(),
    refundedAmount: 200,
    outstandingAmount: 2199,
  }), /Bill outstanding amount does not reconcile/);
});
