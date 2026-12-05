import test from "node:test";
import assert from "node:assert/strict";
import { compareDiscountPriority } from "../src/billing-api.mjs";

const rule = (id, config, effectiveAt, createdAt = effectiveAt) => ({
  id,
  payload: JSON.stringify(config),
  effective_at: effectiveAt,
  created_at: createdAt,
});

test("plan-specific discount outranks a newer all-plans discount", () => {
  const specific = rule("specific", { planIds: ["monthly_once"], bookingTypes: ["monthly"] }, "2026-01-01");
  const general = rule("general", { bookingTypes: ["monthly"] }, "2026-02-01");
  assert.ok(compareDiscountPriority(specific, general) < 0);
});

test("booking-type-specific discount outranks a global rule at equal plan scope", () => {
  const scoped = rule("scoped", { bookingTypes: ["temporary"] }, "2026-01-01");
  const global = rule("global", {}, "2026-02-01");
  assert.ok(compareDiscountPriority(scoped, global) < 0);
});

test("latest effective date wins when discount scope specificity is equal", () => {
  const newer = rule("newer", { bookingTypes: ["monthly"], planIds: ["monthly_once"] }, "2026-03-01");
  const older = rule("older", { bookingTypes: ["monthly"], planIds: ["monthly_once"] }, "2026-02-01");
  assert.ok(compareDiscountPriority(newer, older) < 0);
});

test("creation time and stable id break remaining priority ties", () => {
  const laterCreated = rule("b", { bookingTypes: ["monthly"] }, "2026-01-01", "2026-01-02");
  const earlierCreated = rule("a", { bookingTypes: ["monthly"] }, "2026-01-01", "2026-01-01");
  assert.ok(compareDiscountPriority(laterCreated, earlierCreated) < 0);
});
