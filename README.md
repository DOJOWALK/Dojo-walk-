# DOJO WALK

A bilingual Hindi/English Flutter Android app for managing dog-walking customers, recurring schedules, active walks and walk history.

## Implemented in the current source
- Hindi and English interface with device-language detection and saved override.
- System, Light and Dark appearance settings.
- Orange Material 3 app theme.
- Persistent customer profiles with unique IDs, contact/address, pet details, fees, notes and weekly walk preferences.
- Stop and rejoin customer service without deleting the profile.
- Seven-day recurring schedule preview.
- Start/finish walk session, elapsed-time display, saved history and notes.
- OpenStreetMap route view for saved walks with GPS points, start/end markers and route polyline.
- JSON backup export and restore for customers, walk history, active walk, payments and expenses.
- In-app notification center showing active walk, upcoming 7-day walk reminders and recent completed walks.
- Free Android local notifications without Firebase/OneSignal: a reminder 30 minutes before each scheduled walk and a missed-start alert 1 minute after the scheduled time if the walk has not started. Today's missed walks can also trigger an alert when the app is reopened.
- Notification permission request and Android reboot/package-update receivers are configured in the manual APK workflow. Settings includes a permission button; the 1-minute missed-start alert uses exact alarms, so Android may ask the user to allow Alarms & reminders access.
- Persistent active-walk state and an in-app live-walk return strip.
- Secure cloud-account sign-in foundation: HTTPS Worker URL supplied at build time, password login, device-bound sessions, encrypted token storage, startup session validation, logout, active-device listing and remote revocation of other devices.
- Cloudflare D1 schema and authenticated Worker API for customers, walks, GPS route points and finance records (R2-free), with per-account data isolation.
- Manual authenticated Cloud Sync sends customer profiles, completed and active walks, GPS route points, payments and expenses in retry-safe chunks. Settings also shows server-side record counts and the last fully completed sync. The app retains all local data.

## Compatibility and verification
- Android build is configured for a minimum SDK of 21 (Android 5.0) and creates a universal APK containing Flutter's standard Android ABIs.
- The workflow uses the current Flutter stable channel and Java 17; Android compile/target SDK values are supplied by the Flutter toolchain.
- The app requests location only when a Live Walk is started. It uses a foreground location service while the walk is active; it does not request the separate background-location permission.
- Notification permission and exact-alarm access are optional and are requested only when the user enables walk alerts.

The GPS implementation includes a foreground notification, route-point persistence and approximate distance accumulation. This source has **not yet been build-verified or device-tested**. Android 5.0+ is the configured baseline, not a promise that every manufacturer/device will behave identically. Screen-off tracking, battery restrictions and Recent Apps swipe behavior must be tested on representative devices. Android Force Stop, power-off, or disabled Location can stop tracking.

## Cloud storage status
- The `dojo-walk-main` Cloudflare D1 database, authentication tables and account-isolated application tables have been created/applied.
- Worker code and Android login/device-security UI are committed, but the Worker has **not** been deployed and the owner account has **not** been created.
- The Android app remains in local-only mode until a real HTTPS Worker URL is configured with `--dart-define=DOJO_API_URL=...`.
- Cloud transfer currently runs manually from Settings after a valid cloud login; automatic background sync and downloading/restoring cloud records are not implemented yet. A successful manual run requires every batch to be accepted by the Worker. Local data is retained and no local records are automatically deleted.
- No R2 bucket is required for this current D1-based foundation.

## Build APK
The GitHub Actions workflow is **manual-only**. It does not run on pushes.
1. Open the repository's Actions tab.
2. Select **Build DOJO WALK APK**.
3. Press **Run workflow**.
4. Download the `DOJO-WALK-APK` artifact when the run completes.

The workflow generates Android platform files, installs Flutter dependencies and builds a release APK on GitHub-hosted Linux.

