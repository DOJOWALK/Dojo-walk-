# DOJO WALK Sync API contract

Base URL: `https://dojo-walk-api.dojowalkadmin.workers.dev` (deployment must be updated manually when Worker source changes).

## Request

`POST /v1/sync`

Headers:
- `Authorization: Bearer <SESSION_TOKEN>` (issued by `POST /v1/auth/login`)
- `Content-Type: application/json`

Body:
```json
{
  "customers": [
    { "id": "customer-id", "name": "Customer", "petName": "Pet" }
  ],
  "bookings": [
    {
      "id": "booking-id",
      "customerId": "customer-id",
      "billingPlan": "custom",
      "startDate": "2026-12-01T00:00:00.000",
      "days": [1, 2, 3, 4, 5, 6],
      "customTimes": ["07:00", "13:00", "18:00"],
      "durationMinutes": 30,
      "fee": 4500
    }
  ],
  "walks": [
    {
      "id": "walk-id",
      "customerId": "customer-id",
      "scheduledAt": "2026-12-01T07:00:00.000",
      "startedAt": "2026-12-01T07:02:00.000",
      "finishedAt": "2026-12-01T07:32:00.000",
      "durationSeconds": 1800,
      "distanceMeters": 1200,
      "route": [
        { "lat": 28.60, "lon": 77.40, "accuracy": 8.0 }
      ]
    }
  ],
  "payments": [],
  "expenses": []
}
```

Bookings are stored in the tenant-scoped `cloud_bookings` table. Apply migration `0004_bookings.sql` before deploying the Worker version that accepts booking records. Sync status includes a `bookings` count.

The `route` array is stored in the normalized `cloud_route_points` table, not duplicated in the walk JSON payload. The other walk fields remain in `walks.payload`.

## Success

The API returns `ok: true`, accepted record counts (including `bookings`), and `syncedAt`. Sync status reports stored booking totals alongside customers, walks, GPS points, payments and expenses. The client must compare accepted counts to the submitted counts before marking its local records as synced.

New finance records submitted through sync are validated before D1 writes. Payments and expenses require a non-empty ID and title and a positive safe-integer amount. Payments additionally accept only `cash` or `upi` methods and `advance` or `paid` statuses (omitted metadata uses the Flutter defaults `cash` and `advance`). These checks apply to incoming writes; existing D1 records are not migrated or rewritten.

Sync request collections (`customers`, `bookings`, `walks`, `payments`, `expenses`, and `deletions`) may be omitted when a batch does not contain that record type, matching the Flutter client's one-collection batches. If a collection key is present, its value must be an array; `null`, objects, strings, and other non-array values are rejected with HTTP 400 instead of being silently treated as an empty collection.

## Billing bill creation with an initial payment (migration 0007)

Authenticated `POST /v1/billing/bills` may include an optional `initialPayment` object when the Admin has actually received money:

```json
{
  "customerId": "customer-id",
  "bookingId": "booking-id",
  "bookingType": "monthly",
  "pricingVersionId": "published-price-version-id",
  "planId": "monthly_double",
  "billingPeriodStart": "2026-12-05",
  "billingPeriodEnd": "2027-01-04",
  "idempotencyKey": "bill:booking-id:2026-12-05:2027-01-04",
  "initialPayment": {
    "id": "payment-id",
    "amount": 1000,
    "paymentMethod": "cash_upi",
    "cashAmount": 500,
    "upiAmount": 500,
    "paidAt": "2026-12-05T12:00:00+05:30",
    "reference": "optional-upi-reference",
    "idempotencyKey": "payment:booking-id:2026-12-05"
  }
}
```

The Worker validates the payment amount, method, split and timestamp, then inserts the bill, immutable payment transaction, billing profile changes (for monthly bills), audit records in one D1 batch. Any failed statement rolls back the batch. The bill's received/outstanding totals and billing/payment statuses are initialized from the actual submitted payment. Do not send `initialPayment` when no money has been received; omit it and the bill remains Generated/Pending and Unpaid. `receivedAmount` is not accepted as a substitute for a payment transaction.

The bill and payment have separate idempotency keys. Replaying the bill request with the same bill key and matching already-recorded initial payment returns the existing bill; it never inserts a second payment. If the bill already exists but the initial payment was not part of its original transaction, the Worker returns a conflict and the Admin must use the normal payment-recording endpoint. This endpoint operates on the Admin account's existing cloud customer and booking records; it does not create a customer-facing account or workflow.

## Important limitations before production
- The Worker source and D1 migration are maintained in this repository; deploying the Worker and applying pending migrations are separate manual steps.
- The Worker issues a 30-day bearer session and enforces the maximum age from session creation. Keep the session token in secure device storage; never embed a shared permanent API token in the APK. Keep the session token in secure device storage; never embed a shared permanent API token in the APK.
- The API supports upload/upsert, full-account download and account-scoped deletion tombstones. It does not resolve concurrent edits or field-level conflicts.
- Download uses independent offset cursors for each record group: 100 customers, bookings, walks or finance records and 5,000 GPS points per page. Continue until `nextCursor` is `null`. Offset pagination assumes the account is not being modified during restore.
- Never clear local app data just because a request was sent. Retain it until server acknowledgement and a tested restore path exist.
- No secrets belong in GitHub source files or chat messages.

## Download and merge restore

Authenticated `GET /v1/sync/download` returns the account's customers, bookings, walks with reconstructed GPS routes, payments and expenses. The Android app merges records by ID: existing local records win ID conflicts and cloud-only records are added. This is a non-destructive merge, not field-level conflict resolution. The endpoint is paginated; the Android client fetches every page before merging. Avoid editing/syncing the same account during restore because pagination uses offsets.


## Deletion tombstones (migration 0006)

The `cloud_deletions` table is present in the live D1 database. For a fresh database, apply `cloudflare/d1/migrations/0006_cloud_deletions.sql` before deploying this Worker revision. A sync batch may include up to 500 deletion records in `deletions`, each with an `entityType` of `customer`, `booking`, `walk`, `payment`, or `expense` and its record `id`. The Worker deletes only within the authenticated account and records a tenant-scoped tombstone. Walk deletion cascades to its GPS points. Re-uploading a record clears its matching tombstone. Downloads include a paginated `deletions` array and a `deletions` cursor; The Flutter client applies tombstones when loading Cloud snapshots and merge restores. Payment and expense delete actions send tombstones; customer, booking and walk delete actions are not currently exposed. Test cross-device restore before relying on deletion propagation.


## GPS route point validation

The Worker rejects route points with non-finite or out-of-range latitude/longitude values. When an accuracy value is supplied, it must be a finite number from 0 through 100 metres. Accuracy remains optional for legacy clients. The Flutter tracker now accepts fresh fixes with accuracy up to 25 metres and rejects non-monotonic timestamps and implausible location jumps before adding points to a walk.

## Discounts

Discount rules are created and managed by the owner in Billing & Pricing → Plans. The Worker automatically selects the active rule matching the booking type and plan, validates its effective dates, minimum bill and first-time-customer restriction, and applies the discount to quotes and bills. Booking and quote requests must not include coupon codes or a caller-selected discount ID.
