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
- The Cloudflare Worker is deployed at `https://dojo-walk-api.dojowalkadmin.workers.dev`; the owner account has been created and the one-time bootstrap secret was removed after setup.
- D1 authentication and tenant-isolation migrations (`0002_auth.sql` and `0003_tenant_isolation.sql`) have been applied. The bookings migration (`0004_bookings.sql`) has now been applied to the live D1 database.
- The authenticated Worker API accepts customers, bookings, walks, GPS route points, payments and expenses. Account records are isolated by authenticated user.
- Android Cloud Sync is manual and upload-only. It retains local data and checks the server's accepted record counts. Cloud-to-phone merge restore is available: cloud-only records are added and existing local records win ID conflicts. Field-level conflict resolution, deletion sync, large-account pagination and automatic/background sync are not implemented.
- Build the Android app with `--dart-define=DOJO_API_URL=https://dojo-walk-api.dojowalkadmin.workers.dev` to enable cloud login. A build or device test has not yet been completed.

## Build APK
The GitHub Actions workflow is **manual-only**. It does not run on pushes.
1. Open the repository's Actions tab.
2. Select **Build DOJO WALK APK**.
3. Press **Run workflow**.
4. Download the `DOJO-WALK-APK` artifact when the run completes.

The workflow generates Android platform files, installs Flutter dependencies and builds a release APK on GitHub-hosted Linux.

