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

import { readSyncCollections } from "../src/sync-validation.mjs";

test("allows omitted sync collections for single-collection batches", () => {
  const result = readSyncCollections({ customers: [{ id: "c1" }], complete: true });
  assert.deepEqual(result, {
    customers: [{ id: "c1" }],
    bookings: [],
    walks: [],
    payments: [],
    expenses: [],
    deletions: [],
  });
});

test("rejects explicitly supplied non-array sync collections", () => {
  for (const key of ["customers", "bookings", "walks", "payments", "expenses", "deletions"]) {
    for (const malformed of [null, {}, "not-an-array", 1]) {
      assert.throws(
        () => readSyncCollections({ [key]: malformed }),
        new RegExp(`Invalid ${key} collection`),
        `${key}: ${String(malformed)}`,
      );
    }
  }
});

test("accepts all valid sync collection arrays", () => {
  const result = readSyncCollections({
    customers: [], bookings: [], walks: [], payments: [], expenses: [], deletions: [],
  });
  assert.deepEqual(Object.values(result), [[], [], [], [], [], []]);
});


import { validateRoutePoint } from "../src/route-validation.mjs";

test("accepts valid GPS route points and legacy points without accuracy", () => {
  assert.equal(validateRoutePoint({ lat: 28.6, lon: 77.4, accuracy: 8 }).lat, 28.6);
  assert.equal(validateRoutePoint({ lat: -90, lon: 180 }).lon, 180);
});

test("rejects invalid GPS coordinates and accuracy values", () => {
  for (const point of [
    { lat: 91, lon: 0 },
    { lat: 0, lon: -181 },
    { lat: NaN, lon: 0 },
    { lat: 0, lon: Infinity },
    { lat: 0, lon: 0, accuracy: -1 },
    { lat: 0, lon: 0, accuracy: NaN },
    { lat: 0, lon: 0, accuracy: Infinity },
    { lat: 0, lon: 0, accuracy: "8" },
    { lat: 0, lon: 0, accuracy: 101 },
  ]) {
    assert.throws(() => validateRoutePoint(point), /Invalid GPS route/);
  }
});
