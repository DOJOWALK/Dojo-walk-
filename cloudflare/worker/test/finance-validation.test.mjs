import test from "node:test";
import assert from "node:assert/strict";
import { validateFinanceRecord } from "../src/finance-validation.mjs";

test("accepts valid payment records and returns the trimmed id", () => {
  assert.equal(validateFinanceRecord({
    id: " payment-1 ",
    title: "Morning walk",
    amount: 500,
    paymentMethod: "upi",
    paymentStatus: "paid",
  }, "payment"), "payment-1");
});

test("preserves the Worker defaults for omitted payment fields", () => {
  assert.equal(validateFinanceRecord({
    id: "payment-defaults",
    title: "Advance",
    amount: 1,
  }, "payment"), "payment-defaults");
});

test("rejects missing identifiers and blank titles", () => {
  assert.throws(() => validateFinanceRecord({
    id: "  ", title: "Walk", amount: 100,
  }, "payment"), /Invalid payment id/);
  assert.throws(() => validateFinanceRecord({
    id: "payment-1", title: "  ", amount: 100,
  }, "payment"), /Invalid payment title/);
});

test("rejects non-positive, fractional, unsafe and non-numeric amounts", () => {
  for (const amount of [0, -1, 1.5, Number.MAX_SAFE_INTEGER + 1, NaN, Infinity, "100"]) {
    assert.throws(() => validateFinanceRecord({
      id: "payment-invalid", title: "Walk", amount,
    }, "payment"), /Invalid payment amount/, `amount: ${String(amount)}`);
  }
});

test("rejects unsupported payment methods and statuses", () => {
  assert.throws(() => validateFinanceRecord({
    id: "payment-method", title: "Walk", amount: 100, paymentMethod: "card",
  }, "payment"), /Unsupported payment method/);
  assert.throws(() => validateFinanceRecord({
    id: "payment-status", title: "Walk", amount: 100, paymentStatus: "pending",
  }, "payment"), /Unsupported payment status/);
});

test("accepts valid expense records without applying payment-only fields", () => {
  assert.equal(validateFinanceRecord({
    id: "expense-1",
    title: "Fuel",
    amount: Number.MAX_SAFE_INTEGER,
    paymentMethod: "unsupported",
    paymentStatus: "unsupported",
  }, "expense"), "expense-1");
});
