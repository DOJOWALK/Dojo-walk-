import test from "node:test";
import assert from "node:assert/strict";
import { buildBillWriteStatements } from "../src/billing-api.mjs";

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
