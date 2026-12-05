import test from "node:test";
import assert from "node:assert/strict";
import { handlePublicPricingRequest } from "../src/billing-api.mjs";

function mockEnv({ owners = [{ id: "owner-1" }], pricing = {}, discounts = [] } = {}) {
  return {
    DB: {
      prepare(sql) {
        return {
          bind(...args) {
            return {
              async all() {
                if (sql.includes("FROM auth_users")) return { results: owners };
                if (sql.includes("FROM cloud_discount_configs")) return { results: discounts };
                return { results: [] };
              },
              async first() {
                if (sql.includes("FROM cloud_pricing_versions")) return pricing[args[1]] ?? null;
                return null;
              },
            };
          },
        };
      },
    },
  };
}

const version = (scope, payload) => ({
  id: scope + "-v1",
  version_number: 1,
  pricing_scope: scope,
  effective_at: "2026-12-01T00:00:00.000Z",
  applies_to: JSON.stringify({ customers: "new_only" }),
  payload: JSON.stringify(payload),
});

test("public endpoint returns only current published pricing scopes", async () => {
  const env = mockEnv({
    pricing: {
      monthly: version("monthly", { plans: [{ id: "monthly_single", price: 1999, walksPerDay: 1, walkDurationMinutes: 30 }] }),
      temporary: version("temporary", { plans: [{ id: "temporary_single", price: 99, walksPerDay: 1, walkDurationMinutes: 30 }] }),
      sunday_addon: version("sunday_addon", { enabled: false }),
    },
    discounts: [{
      id: "discount-private",
      payload: JSON.stringify({ label: "Private offer", discountType: "fixed", discountValue: 100 }),
    }],
  });
  const response = await handlePublicPricingRequest(
    new Request("https://worker.example/v1/public/pricing"),
    env,
    new URL("https://worker.example/v1/public/pricing"),
  );
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("access-control-allow-origin"), "*");
  const body = await response.json();
  assert.equal(body.ok, true);
  assert.equal(body.versions.length, 3);
  assert.equal(body.versions[0].scope, "monthly");
  assert.deepEqual(body.discounts, []);
});

test("public endpoint refuses ambiguous multi-owner deployments", async () => {
  const env = mockEnv({ owners: [{ id: "owner-1" }, { id: "owner-2" }] });
  const response = await handlePublicPricingRequest(
    new Request("https://worker.example/v1/public/pricing"),
    env,
    new URL("https://worker.example/v1/public/pricing"),
  );
  assert.equal(response.status, 503);
});

test("public endpoint supports preflight and rejects writes", async () => {
  const env = mockEnv();
  const options = await handlePublicPricingRequest(
    new Request("https://worker.example/v1/public/pricing", { method: "OPTIONS" }),
    env,
    new URL("https://worker.example/v1/public/pricing"),
  );
  assert.equal(options.status, 204);
  const post = await handlePublicPricingRequest(
    new Request("https://worker.example/v1/public/pricing", { method: "POST" }),
    env,
    new URL("https://worker.example/v1/public/pricing"),
  );
  assert.equal(post.status, 405);
});
