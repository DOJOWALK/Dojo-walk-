import test from "node:test";
import assert from "node:assert/strict";
import { adjustmentReversalDelta } from "../src/billing-api.mjs";

test("reversing a credit increases the bill balance", () => {
  assert.equal(adjustmentReversalDelta("credit", 250), -250);
});

test("reversing a debit reduces the bill balance", () => {
  assert.equal(adjustmentReversalDelta("debit", 175), 175);
});

test("only valid positive credit or debit adjustments can be reversed", () => {
  assert.throws(() => adjustmentReversalDelta("refund", 100), /Only credit or debit/);
  assert.throws(() => adjustmentReversalDelta("credit", 0), /Invalid reversal amount/);
  assert.throws(() => adjustmentReversalDelta("debit", 1.5), /Invalid reversal amount/);
});

import { validateAdjustmentAgainstBill } from "../src/billing-api.mjs";

test("closed bills reject every new adjustment", () => {
  assert.throws(() => validateAdjustmentAgainstBill({billing_status:"cancelled",outstanding_amount_rupees:500},"debit",100), /cannot be adjusted/);
  assert.throws(() => validateAdjustmentAgainstBill({billing_status:"refunded",outstanding_amount_rupees:0},"refund",100), /cannot be adjusted/);
});

test("credit adjustments cannot exceed the outstanding bill balance", () => {
  assert.doesNotThrow(() => validateAdjustmentAgainstBill({billing_status:"pending",outstanding_amount_rupees:250},"credit",250));
  assert.throws(() => validateAdjustmentAgainstBill({billing_status:"pending",outstanding_amount_rupees:250},"credit",251), /cannot exceed/);
  assert.doesNotThrow(() => validateAdjustmentAgainstBill({billing_status:"pending",outstanding_amount_rupees:0},"debit",500));
});

import { isFullyRefunded } from "../src/billing-api.mjs";

test("overpayment is not fully refunded until every received rupee is returned", () => {
  assert.equal(isFullyRefunded(100, 150, 100), false);
  assert.equal(isFullyRefunded(100, 150, 149), false);
  assert.equal(isFullyRefunded(100, 150, 150), true);
});

test("refund of a partially paid bill does not mark the whole bill refunded", () => {
  assert.equal(isFullyRefunded(100, 50, 50), false);
});

test("fully paid bill is refunded when its full received amount is returned", () => {
  assert.equal(isFullyRefunded(100, 100, 100), true);
});
