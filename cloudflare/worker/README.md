# DOJO WALK Cloudflare API (R2-free)

Authenticated API for the DOJO WALK D1 database. No R2 dependency.

## Authentication design
- One owner account is created once through `POST /v1/auth/setup`, protected by the Worker secret `BOOTSTRAP_SECRET`.
- Setup accepts an email and password (minimum 12 characters). Passwords are salted and derived with PBKDF2-SHA-256 (310,000 iterations); plaintext passwords are never stored.
- Login uses email, password, a persistent app-generated device ID and a device name.
- Login issues a random 256-bit session token. Only its SHA-256 hash is stored in D1.
- Sessions expire after 30 days. A maximum of 3 active devices is allowed per account.
- A device can be revoked; all its sessions then stop working.
- The sync endpoint accepts only an active device session. No static API token is embedded in the APK.

## Endpoints
- `GET /health`: liveness check.
- `POST /v1/auth/setup`: one-time owner setup; header `x-setup-secret`.
- `POST /v1/auth/login`: email/password/deviceId/deviceName; returns session token.
- `GET /v1/auth/me`: validate session.
- `POST /v1/auth/logout`: revoke current session.
- `POST /v1/auth/revoke-device`: revoke a device ID and its sessions.
- `POST /v1/sync`: authenticated batch upsert of customers, walks, GPS points and finance data.

## Required D1 migration
Apply `cloudflare/d1/migrations/0002_auth.sql` to `dojo-walk-main` before using these endpoints. `schema.sql` also includes the full schema for fresh setup.

## Safe first-time setup (manual)
1. The migration has been applied to the live `dojo-walk-main` database and the three authentication tables were verified.
2. Set a long random `BOOTSTRAP_SECRET` as a Worker secret in Cloudflare.
3. Deploy the Worker manually.
4. Call the setup endpoint once from a trusted private environment using the secret header. Never put the secret in the app, GitHub, or chat.
5. Remove the `BOOTSTRAP_SECRET` Worker secret immediately after owner creation.
6. Keep the password and session token private. Store the session token on Android using Android Keystore-backed secure storage.

The setup endpoint refuses to create another owner once an account exists. Do not enable public sign-up without adding email verification and abuse controls.

## Important status
This is backend authentication code only. The migration has not been applied, Worker has not been deployed, and Flutter login/device screens are not connected yet. Do not delete phone data until a later authenticated sync has confirmed every record.


## Flutter client
The Android client now includes a login screen, a persistent random device ID, Android device name reporting, encrypted session-token storage, session validation at app startup, and logout API support in the auth service. The client does not contain the bootstrap secret or a static API token.

Configure the deployed HTTPS Worker URL at build time with:
`--dart-define=DOJO_API_URL=https://YOUR-WORKER-DOMAIN`

Do not use a placeholder URL in a production build. If the define is omitted, the app remains in its current local-only mode and cloud login is shown as unavailable. After the Worker is deployed and the owner account is provisioned, build the APK with the real HTTPS URL. The current repository changes have not been compiled or device-tested.
