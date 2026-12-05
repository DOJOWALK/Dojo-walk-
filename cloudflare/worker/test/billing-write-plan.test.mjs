import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { buildBillWriteStatements, onboardingPayloadMatches, stampOnboardingCustomer, billReplayMatches, paymentReplayMatches, adjustmentReplayMatches, onboardingBookingMatchesPlan } from "../src/billing-api.mjs";

function makeDb() {
  const prepared = [];
  return {
    prepared,
    prepare(sql) {
      const statement = {
        sql,
        args: [],
        bind(...args) { this.args = args; return this; },
      };
      prepared.push(statement);
      return statement;
    },
  };
}

test("builds bill, initial payment, coupon, monthly profile and audit writes together", () => {
  const DB = makeDb();
  const start = new Date("2026-12-05T00:00:00.000Z");
  const end = new Date("2027-01-04T00:00:00.000Z");
  const statements = buildBillWriteStatements({
    env: { DB },
    userId: "owner-1",
    body: { initialPayment: { reference: "upi-ref-1" }, sundayAddonSelected: false },
    id: "bill-1",
    customerId: "customer-1",
    bookingId: "booking-1",
    planId: "monthly_double",
    invoiceNumber: "DW-20261205-00000001",
    idempotencyKey: "bill:booking-1:2026-12-05:2027-01-04",
    start, end, invoiceDate: start, dueDate: null,
    billingStatus: "partially_paid", payment: "partially_paid",
    original: 2999, addon: 0, discount: 100,
    finalAmount: 2899, receivedAmount: 500, outstandingAmount: 2399,
    versionId: "price-v1",
    snapshot: { bookingType: "monthly", planId: "monthly_double", finalAmount: 2899 },
    created: "2026-12-05T10:00:00.000Z",
    initialPayment: {
      id: "payment-1", paidAmount: 500, method: "upi", cash: 0, upi: 500,
      paidAt: "2026-12-05T10:00:00.000Z",
      idempotencyKey: "payment-request-1", payload: {},
    },
    discountResult: { amount: 100, code: "SAVE100" },
    bookingType: "monthly", monthlyProfile: null,
    nextRenewalDate: new Date("2027-01-05T00:00:00.000Z"),
    joiningDate: start, anchorDay: 5, addonVersionId: null,
  });

  assert.equal(statements.length, 7);
  assert.equal(statements, DB.prepared);
  assert.match(statements[0].sql, /INSERT INTO cloud_bills/);
  assert.match(statements[1].sql, /INSERT INTO cloud_billing_payments/);
  assert.match(statements[2].sql, /initial_payment_recorded/);
  assert.match(statements[3].sql, /bill_generated/);
  assert.match(statements[4].sql, /INSERT INTO cloud_coupon_redemptions/);
  assert.match(statements[5].sql, /INSERT INTO cloud_billing_profiles/);
  assert.match(statements[6].sql, /billing_profile_created/);
  assert.equal(statements[1].args[8], "upi-ref-1");
  assert.equal(statements[5].args[12], "active");
});


test("onboarding replay ignores audit timestamps but compares business data", () => {
  const storedCustomer = {
    id: "customer-1",
    name: "Rex Owner",
    createdAt: "2026-12-05T10:00:00.000Z",
    updatedAt: "2026-12-05T10:00:00.000Z",
    pets: [{ id: "pet-1", name: "Rex" }],
  };
  const retryCustomer = {
    ...storedCustomer,
    createdAt: "2026-12-05T10:01:00.000Z",
    updatedAt: "2026-12-05T10:01:00.000Z",
  };
  assert.equal(onboardingPayloadMatches(storedCustomer, retryCustomer), true);
  assert.equal(onboardingPayloadMatches(storedCustomer, {
    ...retryCustomer,
    phone: "9999999999",
  }), false);
  assert.equal(onboardingPayloadMatches(storedCustomer, {
    ...retryCustomer,
    pets: [{ id: "pet-1", name: "Different pet" }],
  }), false);
});

test("onboarding replay preserves booking schedule and dates as business data", () => {
  const storedBooking = {
    id: "booking-1",
    customerId: "customer-1",
    startDate: "2026-12-05",
    endDate: "2026-12-31",
    customTimes: ["07:00", "12:00"],
    createdAt: "2026-12-05T10:00:00.000Z",
    updatedAt: "2026-12-05T10:00:00.000Z",
  };
  assert.equal(onboardingPayloadMatches(storedBooking, {
    ...storedBooking,
    createdAt: "2026-12-05T10:02:00.000Z",
    updatedAt: "2026-12-05T10:02:00.000Z",
  }), true);
  assert.equal(onboardingPayloadMatches(storedBooking, {
    ...storedBooking,
    endDate: "2027-01-01",
  }), false);
  assert.equal(onboardingPayloadMatches(storedBooking, {
    ...storedBooking,
    customTimes: ["07:00", "13:00"],
  }), false);
});

test("server onboarding timestamp overrides client-supplied creation dates", () => {
  const candidate = {
    id: "customer-1",
    createdAt: "2000-01-01T00:00:00.000Z",
    updatedAt: "2000-01-01T00:00:00.000Z",
    name: "Rex Owner",
  };
  const stamped = stampOnboardingCustomer(candidate, "2026-12-05T10:00:00.000Z");
  assert.equal(stamped.createdAt, "2026-12-05T10:00:00.000Z");
  assert.equal(stamped.updatedAt, "2026-12-05T10:00:00.000Z");
  assert.equal(stamped.name, candidate.name);
  assert.equal(candidate.createdAt, "2000-01-01T00:00:00.000Z");
});

test("bill idempotency replay must match original customer, booking, plan and period", () => {
  const replay = {
    customer_id: "customer-1",
    booking_id: "booking-1",
    pricing_version_id: "price-v1",
    billing_period_start: "2026-12-05",
    billing_period_end: "2027-01-04",
    payload: JSON.stringify({ bookingType: "monthly", planId: "monthly_double" }),
  };
  const request = {
    customerId: "customer-1", bookingId: "booking-1",
    pricingVersionId: "price-v1", planId: "monthly_double",
    billingPeriodStart: "2026-12-05", billingPeriodEnd: "2027-01-04",
    bookingType: "monthly",
  };
  assert.equal(billReplayMatches(replay, request), true);
  for (const [key, value] of [
    ["customerId", "customer-2"], ["bookingId", "booking-2"],
    ["pricingVersionId", "price-v2"], ["planId", "monthly_quad"],
    ["billingPeriodEnd", "2027-02-04"], ["bookingType", "temporary"],
  ]) {
    assert.equal(billReplayMatches(replay, { ...request, [key]: value }), false, key);
  }
});


test("existing-customer rebooking must match published plan walk count and duration", () => {
  const monthly = {
    billingPlan: "monthly_quad",
    durationMinutes: 30,
    walkSession: "both",
    customTimes: ["06:00", "10:00", "14:00", "19:00"],
  };
  assert.equal(onboardingBookingMatchesPlan(monthly, "monthly", {
    walksPerDay: 4, walkDurationMinutes: 30,
  }), true);
  assert.equal(onboardingBookingMatchesPlan(monthly, "monthly", {
    walksPerDay: 3, walkDurationMinutes: 30,
  }), false);
  assert.equal(onboardingBookingMatchesPlan(monthly, "monthly", {
    walksPerDay: 4, walkDurationMinutes: 45,
  }), false);
  assert.equal(onboardingBookingMatchesPlan(monthly, "temporary", {
    walksPerDay: 4, walkDurationMinutes: 30,
  }), false);
});

test("temporary rebooking supports one to four explicitly configured walk slots", () => {
  for (let count = 1; count <= 4; count++) {
    const booking = {
      billingPlan: "temporary",
      durationMinutes: 30,
      walkSession: count === 1 ? "morning" : "both",
      customTimes: Array.from({ length: count }, (_, index) =>
        `${String(6 + index * 3).padStart(2, "0")}:00`),
    };
    assert.equal(onboardingBookingMatchesPlan(booking, "temporary", {
      walksPerDay: count, walkDurationMinutes: 30,
    }), true, `walk count ${count}`);
  }
  assert.equal(onboardingBookingMatchesPlan({
    billingPlan: "monthly_once", durationMinutes: 30, customTimes: ["07:00"],
  }, "temporary", { walksPerDay: 1, walkDurationMinutes: 30 }), false);
});


test("bill replay rejects changed coupon, discount and Sunday Add-on selection", () => {
  const replay = {
    customer_id: "customer-1", booking_id: "booking-1", pricing_version_id: "price-v1",
    billing_period_start: "2026-12-05", billing_period_end: "2027-01-04",
    payload: JSON.stringify({ bookingType: "temporary", planId: "temporary_double", couponCode: "SAVE10", discountConfigId: null, sundayAddonSelected: false }),
  };
  const request = {
    customerId: "customer-1", bookingId: "booking-1", pricingVersionId: "price-v1",
    planId: "temporary_double", billingPeriodStart: "2026-12-05", billingPeriodEnd: "2027-01-04",
    bookingType: "temporary", couponCode: "save10", discountConfigId: null, sundayAddonSelected: false,
  };
  assert.equal(billReplayMatches(replay, request), true);
  assert.equal(billReplayMatches(replay, { ...request, couponCode: "SAVE20" }), false);
  assert.equal(billReplayMatches(replay, { ...request, discountConfigId: "discount-2", couponCode: null }), false);
  assert.equal(billReplayMatches(replay, { ...request, sundayAddonSelected: true }), false);
  assert.equal(billReplayMatches(replay, { ...request, sundayAddonVersionId: "addon-v2" }), false);
  assert.equal(billReplayMatches(replay, { ...request, expectedFinalAmount: 1234 }), false);
});

test("payment replay requires the same bill and immutable payment details", () => {
  const existing = {
    id: "payment-1", bill_id: "bill-1", customer_id: "customer-1", amount_rupees: 500,
    payment_method: "cash", cash_amount_rupees: 500, upi_amount_rupees: 0, reference: null,
    paid_at: "2026-12-05T10:00:00.000Z", payload: JSON.stringify({ source: "manual" }),
  };
  const request = {
    id: "payment-1", billId: "bill-1", customerId: "customer-1", paidAmount: 500,
    method: "cash", cash: 500, upi: 0, reference: null, paidAt: "2026-12-05T10:00:00.000Z",
    payload: { source: "manual" },
  };
  assert.equal(paymentReplayMatches(existing, request), true);
  assert.equal(paymentReplayMatches(existing, { ...request, billId: "bill-2" }), false);
  assert.equal(paymentReplayMatches(existing, { ...request, paidAmount: 600 }), false);
  assert.equal(paymentReplayMatches(existing, { ...request, payload: { source: "other" } }), false);
});

test("adjustment replay requires the same bill, type, amount, reason and payload", () => {
  const existing = {
    id: "adjustment-1", bill_id: "bill-1", adjustment_type: "refund", amount_rupees: 200,
    reason: "Refund approved", payload: JSON.stringify({ channel: "cash" }),
  };
  const request = {
    id: "adjustment-1", billId: "bill-1", type: "refund", amount: 200,
    reason: "Refund approved", payload: { channel: "cash" },
  };
  assert.equal(adjustmentReplayMatches(existing, request), true);
  assert.equal(adjustmentReplayMatches(existing, { ...request, billId: "bill-2" }), false);
  assert.equal(adjustmentReplayMatches(existing, { ...request, amount: 250 }), false);
  assert.equal(adjustmentReplayMatches(existing, { ...request, type: "credit" }), false);
});

test("coupon redemption trigger enforces active dates and both usage limits", () => {
  const migration = readFileSync(
    new URL("../../d1/migrations/0009_coupon_redemption_limits.sql", import.meta.url),
    "utf8",
  );
  assert.match(migration, /BEFORE INSERT ON cloud_coupon_redemptions/);
  assert.match(migration, /c\.usage_limit/);
  assert.match(migration, /c\.per_customer_limit/);
  assert.match(migration, /c\.starts_at<=NEW\.redeemed_at/);
  assert.match(migration, /c\.expires_at>=NEW\.redeemed_at/);
  assert.match(migration, /RAISE\(ABORT, 'Coupon usage limit reached'\)/);
  assert.match(migration, /RAISE\(ABORT, 'Customer coupon usage limit reached'\)/);
});
