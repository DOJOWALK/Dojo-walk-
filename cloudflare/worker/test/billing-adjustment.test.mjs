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
