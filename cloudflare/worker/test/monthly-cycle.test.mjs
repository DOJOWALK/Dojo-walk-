import test from "node:test";
import assert from "node:assert/strict";
import { anchoredCycleDate, mergeBillingProfilePayload, nextAnchoredDate } from "../src/billing-api.mjs";

const day = (value) => new Date(value + "T00:00:00.000Z");
const key = (value) => value.toISOString().slice(0, 10);

test("a January 31 membership renews on February's last day then returns to March 31", () => {
  const joining = day("2026-01-31");
  const february = nextAnchoredDate(joining, joining, 31);
  assert.equal(key(february), "2026-02-28");
  assert.equal(key(nextAnchoredDate(joining, february, 31)), "2026-03-31");
});

test("the original anchor day is retained after a short month", () => {
  const joining = day("2028-01-31");
  const february = nextAnchoredDate(joining, joining, 31);
  assert.equal(key(february), "2028-02-29");
  assert.equal(key(nextAnchoredDate(joining, february, 31)), "2028-03-31");
});

test("billing period end preserves a day-31 anchor through February", () => {
  const februaryStart = day("2026-02-28");
  const nextRenewal = anchoredCycleDate(31, 2026, 2);
  assert.equal(key(nextRenewal), "2026-03-31");
  assert.equal(key(new Date(nextRenewal.getTime() - 86400000)), "2026-03-30");
  assert.equal(key(februaryStart), "2026-02-28");
});

test("renewal updates preserve unrelated billing profile details", () => {
  const merged = mergeBillingProfilePayload(JSON.stringify({
    customerNote: "Call before arrival",
    customDueArrangement: "weekly",
    pricingVersionId: "old-version",
  }), {
    pricingVersionId: "new-version",
    planId: "monthly-double",
    sundayAddonSelected: true,
  });
  assert.equal(merged.customerNote, "Call before arrival");
  assert.equal(merged.customDueArrangement, "weekly");
  assert.equal(merged.pricingVersionId, "new-version");
  assert.equal(merged.planId, "monthly-double");
  assert.equal(merged.sundayAddonSelected, true);
});

test("invalid billing profile payload is rejected rather than discarded", () => {
  assert.throws(() => mergeBillingProfilePayload("{invalid", { planId: "monthly-single" }));
});
