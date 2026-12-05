import test from "node:test";
import assert from "node:assert/strict";
import { nextAnchoredDate } from "../src/billing-api.mjs";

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
