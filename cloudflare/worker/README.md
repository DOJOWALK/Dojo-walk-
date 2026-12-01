# DOJO WALK Cloudflare API (R2-free)

This Worker is the authenticated API layer for the existing D1 database. It does not use R2.

## Files
- `src/index.ts`: authenticated batch sync endpoint.
- `wrangler.jsonc`: D1 binding for `dojo-walk-main`.
- `../d1/schema.sql`: database schema.

## Security
The API requires a Worker secret named `API_TOKEN`. Never put the token in GitHub, source code, screenshots, or a public issue. Do not deploy a public unauthenticated sync endpoint.

Before deployment, generate a long random token in a password manager and configure it as a Worker secret using the Cloudflare dashboard or a secure local Wrangler prompt. The Android app still needs a proper user/device authentication design before production sync: a static token embedded in an APK can be extracted. Do not embed `API_TOKEN` in the app.

## Endpoint
- `GET /health`: non-sensitive liveness check.
- `POST /v1/sync`: bearer-authenticated batch upsert of customers, walks and GPS route points, payments and expenses.

The endpoint never deletes rows. The app must retain its local data until it receives a successful response and verifies the accepted counts. This initial API is a foundation; it is not yet connected to the Android app.

## Deploy (manual only)
No GitHub Actions workflow deploys this Worker. Review the source and configuration first. Deploy manually only after authentication and the app's device-login flow are ready.
