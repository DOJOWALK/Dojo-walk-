# DOJO WALK Cloudflare API (R2-free)

Authenticated API for the DOJO WALK D1 database. No R2 dependency.

## Authentication design
- One owner account is created once through `POST /v1/auth/setup`, protected by the Worker secret `BOOTSTRAP_SECRET`.
- Setup accepts an email and password (minimum 12 characters). Passwords are salted and derived with PBKDF2-SHA-256 (100,000 iterations); plaintext passwords are never stored.
- Login uses email, password, a persistent app-generated device ID and a device name.
- Login issues a random 256-bit session token. Only its SHA-256 hash is stored in D1.
- Sessions expire after 30 days. The Worker also enforces the 30-day maximum from session creation, including sessions issued by older revisions.
- Only one device can remain active per account. A successful login on a new device atomically revokes every previous device and session; the signing-in device becomes the only active device.
- A device can be revoked; all its sessions then stop working. A replaced device receives `SESSION_REPLACED` from `/v1/auth/me`.
- The sync endpoint accepts only an active device session. No static API token is embedded in the APK.

## Endpoints
- `GET /health`: liveness check.
- `GET /setup`: mobile-friendly one-time owner setup page; requires `BOOTSTRAP_SECRET` to be configured first.
- `POST /v1/auth/setup`: one-time owner setup; header `x-setup-secret`.
- `POST /v1/auth/login`: email/password/deviceId/deviceName; returns session token.
- `GET /v1/auth/me`: validate session.
- `GET /v1/auth/devices`: list the account's active devices, marking the current device.
- `POST /v1/auth/logout`: revoke current session.
- `POST /v1/auth/revoke-device`: revoke another device ID and all its sessions; the current device must use logout.
- `GET /v1/sync/status`: authenticated account-scoped record counts and last completed sync time.
- `POST /v1/sync`: authenticated batch upsert of customers, bookings, walks, GPS points and finance data.
- `GET /v1/sync/download`: authenticated paginated download of customers, bookings, walks, GPS route points, payments, expenses and deletion tombstones. Use the returned `nextCursor` values as query parameters until `nextCursor` is `null`.

## D1 schema and migration status
The live `dojo-walk-main` database has the base schema and migrations `0002_auth.sql`, `0003_tenant_isolation.sql`, `0004_bookings.sql` and `0005_login_rate_limits.sql` applied. The `cloud_deletions` table from migration `0006_cloud_deletions.sql` was also verified in the live database. Migrations `0007_billing_pricing.sql` and `0008_owner_profile.sql` are pending on the live database.

**Fresh database:** apply `cloudflare/d1/schema.sql` once. It is a complete schema snapshot and already includes the structures from migrations 0002–0008; do not run the numbered migrations on top of it.

**Existing live database:** do not reapply `schema.sql`. Apply only migrations not yet present, in numeric order. For the currently documented live database, apply pending migrations in numeric order, including 0007–0010 (0009 is a legacy coupon-limit migration; 0010 removes that obsolete coupon storage). Migration 0008 assumes `auth_users` already exists from migration 0002. The full `schema.sql` includes the `owner_name` and `phone` columns, so it is an alternative fresh-database setup path, not a pre-migration baseline.

## Safe first-time setup (manual)
1. The base schema and authentication migration have been applied to the live `dojo-walk-main` database; the auth tables were verified.
2. Set a long random `BOOTSTRAP_SECRET` as a Worker secret in Cloudflare.
3. Open `https://dojo-walk-api.dojowalkadmin.workers.dev/setup` on a trusted device, enter the secret, owner email and a strong password, then submit. The page sends the details over HTTPS and does not store the secret or password.
4. Remove the `BOOTSTRAP_SECRET` Worker secret immediately after owner creation.
5. Keep the password and session token private. The Android client stores the session token in encrypted secure storage.

The setup endpoint refuses to create another owner once an account exists. Do not enable public sign-up without adding email verification and abuse controls.

## Deployment status
The Worker `dojo-walk-api` is deployed to `https://dojo-walk-api.dojowalkadmin.workers.dev`. The last deployment recorded here is version 12 from 2026-12-03, built from commit `978b656c0a785554279c5aa4f301d0e1c6d18c80` with 100% traffic. This is not the current repository `main` commit; source changes made after that deployment are not live until a separately approved Worker deployment. The D1 binding and every-minute Cron Trigger were verified after that deployment. The `/setup` page is deployed, the owner account has been created, and the one-time `BOOTSTRAP_SECRET` was removed after setup. Migrations 0002–0006 are recorded as applied; migrations 0007 and 0008 are pending and must not be assumed available to the deployed Worker. The Flutter login, session gate, logout and device-management UI are included in source. CI build verification is recorded in repository Actions history; physical-device login and recovery still require testing. Build the Android app with `--dart-define=DOJO_API_URL=https://dojo-walk-api.dojowalkadmin.workers.dev`. Do not delete phone data until a tested restore path exists.


## Flutter client
The Android client includes a login screen, persistent random device ID, Android device name reporting, encrypted session-token storage, startup and foreground/periodic session validation, logout, active-device listing, and remote revocation of other devices. When a new device signs in, an older device hides business screens, stops GPS tracking, displays a mandatory one-button acknowledgement, and returns to the login screen. A relaunched old device detects the revoked session at startup and shows the same notice. If the server cannot be reached temporarily, the app preserves the session token, but business records are Cloud-only: a cold start while offline cannot open customer or walk data. There is no encrypted offline business-data cache yet. The client does not contain the bootstrap secret or a static API token.

Configure the deployed HTTPS Worker URL at build time with:
`--dart-define=DOJO_API_URL=https://YOUR-WORKER-DOMAIN`

Do not use a placeholder URL in a production build. If the define is omitted, the app remains in its current local-only mode and cloud login is shown as unavailable. After the Worker is deployed and the owner account is provisioned, build the APK with the real HTTPS URL. The repository's GitHub Actions workflow performs Flutter tests, analysis and APK compilation. Physical-device behavior still requires testing.


## Manual sync client
The Android client writes normal business-record changes to Cloud immediately after authenticated operations. It does not provide offline business-data access or background reconciliation. The Settings screen contains device security only; sync status and restore controls are not exposed there. The client applies account-scoped deletion tombstones when loading Cloud snapshots. Payment and expense delete actions write tombstones; customer, booking and walk delete actions are not currently exposed. Cloud merge restore validates downloaded records before applying them and attempts to roll both local data stores back if a persistence step fails.


## Account data isolation
Application records are written only to `cloud_customers`, `cloud_bookings`, `cloud_walks`, `cloud_route_points`, and `cloud_finance_records`. Every row is keyed by the authenticated `user_id`; status counts and last-sync timestamps are also account-scoped. Migration `0003_tenant_isolation.sql` has been applied to the live database. Legacy pre-tenant tables remain unused and are not returned by the API.

## Download / restore
The authenticated `GET /v1/sync/download` endpoint returns customers, bookings, walks and reconstructed GPS routes, payments and expenses. The Android client performs a non-destructive ID-based merge; local records win same-ID conflicts. This is not field-level conflict resolution. The endpoint pages customers, bookings, walks and finance records in groups of 100, and GPS route points in groups of 5,000. The Android client fetches all pages before applying the merge. Offset pagination is intended for a stable dataset; avoid writing to the account during a restore.


## Login abuse protection

The login endpoint uses durable D1-backed throttling. Failed login requests are counted in a rolling 15-minute window using hashed source-IP and source-IP-plus-account buckets. More than 8 attempts for one account/source pair or more than 30 attempts from one source IP are temporarily rejected with HTTP 429. Raw IP addresses and email addresses are not stored in the throttle table. Migration `0005_login_rate_limits.sql` is applied to the live database used by the deployed Worker.


## Deletion propagation (migration 0006)

The Worker source supports account-scoped deletion tombstones for customers, bookings, walks, payments and expenses. Apply migration `0006_cloud_deletions.sql` to the live D1 database before deploying this Worker revision. Tombstones are included in paginated downloads. The Android client consumes tombstones during Cloud loads and merge restores. Finance deletion actions send tombstones for payments and expenses. Customer, booking and walk deletion actions are not currently exposed. Device recovery and cross-device behavior still require physical-device tests.

## Worker validation tests

The finance-record validator is shared by the Worker and its Node.js regression tests. From the repository root, run:

```sh
node --test cloudflare/worker/test/finance-validation.test.mjs
```

These tests cover required identifiers and titles, positive safe-integer amounts, payment methods and statuses, default payment values, expense-specific validation, and sync-envelope collection types. Omitted collections remain valid for the client's one-collection batches; explicitly supplied collections must be arrays. These are source-level unit tests; they do not contact D1 or deploy the Worker.


## GPS route quality safeguards

The Flutter tracker accepts GPS fixes with accuracy up to 25 metres and filters duplicate/out-of-order timestamps and implausible movement jumps before Cloud writes. The app validates coordinates and accuracy again at the data boundary. The Worker validates coordinate ranges and, when supplied, requires GPS accuracy to be a finite value from 0 to 100 metres. Accuracy remains optional for older clients.

## Versioned pricing and billing foundation (migration 0007)

Migration `0007_billing_pricing.sql` adds account-scoped pricing versions, discount configurations, billing records, separate immutable payment transactions, immutable adjustment/refund entries, billing-cycle profiles, Admin holiday calendar and immutable audit events. Migration `0010_remove_coupons.sql` removes legacy coupon tables after migrations 0007–0009. Money is stored as integer whole rupees; SQLite REAL is not used for financial amounts.

Authenticated Worker routes now exist in source:
- `GET /v1/pricing`, `POST /v1/pricing/drafts`, `POST /v1/pricing/:id/publish`
- `GET|POST /v1/billing/bills`
- `POST /v1/billing/bills/:billId/due-date`, `POST /v1/billing/bills/:billId/cancel`
- `GET /v1/billing/invoices/:billId`
- `GET|POST /v1/billing/payments`
- `POST /v1/billing/adjustments`
- `GET|POST /v1/billing/discounts`, `POST /v1/billing/discounts/:id` (status)
- `GET|POST /v1/billing/holidays`, `POST /v1/billing/holidays/:id` (update/deactivate)
- `GET|POST /v1/billing/profiles`
- `GET /v1/billing/summary`

Bill generation resolves the selected plan from an effective published pricing version. Temporary billable days are calculated from the Admin-managed holiday calendar, retaining Sundays as billable days. Monthly Sunday Add-on prices are resolved from a separate published add-on version. The effective Admin-configured discount is applied automatically from Pricing settings; no coupon or booking-time discount selection is supported. Payments are posted as distinct idempotent records, including Cash+UPI split. Adjustments and refunds are recorded separately and update the outstanding/payment status without rewriting the original invoice price snapshot. Invoice detail includes the immutable bill snapshot, payment history and adjustment history.

Flutter source now includes an owner-only Billing & Pricing page reachable from Manage. It calls the authenticated billing APIs for summary, pricing versions, plan publication, standard rate, Sunday Add-on, bill generation from an existing booking, payment entry, invoice PDF save/share, Pricing-managed discount rules and holiday calendar and due-date changes. The Add New Customer flow and existing Finance/Reports pages are not yet fully migrated to this new billing ledger.

**Rollout status:** all of the above is source code only. Migration 0007 has NOT been applied to live D1 and Worker routes have NOT been deployed. The new page will not work against the currently deployed Worker until migration and Worker rollout are explicitly approved and completed. Do not treat the new billing workflow as live.
