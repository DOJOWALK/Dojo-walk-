# DOJO WALK

A bilingual Hindi/English Flutter Android app for managing dog-walking customers, recurring schedules, live walks, bookings, finance and walk history.

## Implemented in the current source

- Hindi and English interface with device-language detection and saved override.
- System, Light and Dark appearance settings.
- Persistent customer profiles, pet details, recurring schedules and booking history.
- Start/finish walk sessions, elapsed time, GPS route, notes and saved history.
- Live-walk Pee and Poop counters with confirmation.
- Customer Unavailable records and booking closure reasons.
- Finance tracking for payments and expenses, including booking-linked payments.
- Customer PDF reports with preview, share and save-to-phone actions.
- JSON backup export and restore for customers, bookings, walk history, active walk, payments and expenses.
- In-app notification center and local walk reminders.
- Secure cloud-account login, device-bound sessions, encrypted token storage, logout and remote device revocation.
- Cloudflare Worker API and D1 storage with account-scoped records, bookings, walks, route points and finance entries.
- Internet-required operation: customer, booking, walk and finance data are stored in Cloud; offline business-data access and background reconciliation are not provided.

## Walk timing rules

- DOJO WALK has Morning, optional Afternoon, and Evening sessions; there is no Night session.
- A scheduled walk can start from 30 minutes before its scheduled time.
- Late is a display-only state beginning exactly 5 minutes after the scheduled time. Late does not block starting.
- Latest start deadlines are fixed by the session inferred from the scheduled time: Morning before 12:00 -> 11:00 IST; Afternoon 12:00-16:59 -> 17:00 IST; Evening 17:00 onward -> 22:00 IST.
- The exact deadline remains startable. A walk becomes Missed only after the deadline has passed and it has not started.
- Started / in-progress walks are never auto-marked Missed or stopped; the owner finishes them normally, even if the walk duration extends past the session deadline.
- App-side missed-history backfill and the Cloudflare Worker use the same session-deadline rule.
- Owner can change one scheduled walk's time on that date only, including while it is Late but before its Missed deadline. The change is stored on the booking as an auditable date-specific override (original/new time, session, reason and update timestamp), syncs to the Cloudflare Worker, and does not mutate the recurring schedule or following days.
- One-off time changes stay on the same date, require a reason, must fit the selected time's session deadline, and are rejected if they overlap another booking's scheduled walk. Customer Unavailable and Sunday Make-up Walk remain separate actions.

## Business timezone and timestamps

- DOJO WALK uses `Asia/Kolkata` (IST) as its business timezone, independent of the phone's configured timezone.
- Walk scheduled/rescheduled times, booking calendar dates, finance entry dates, billing month boundaries, late/missed deadlines and reminders are interpreted using IST.
- Actual walk event timestamps (start and finish) are stored with an explicit timezone offset; legacy timestamps without an offset are interpreted as IST wall-clock values.
- The Cloudflare Worker scheduling logic also uses `Asia/Kolkata`. Device and server must retain this same business-timezone contract.
- Customer and booking records carry optional `createdAt` and `updatedAt` audit timestamps. New records receive both timestamps; edits refresh `updatedAt` and preserve an existing `createdAt`.
- Payment and expense records carry the same audit fields. Existing records without audit fields remain readable; their historical creation time is not guessed or backfilled.

## Android compatibility and build

- Minimum Android SDK: 21 (Android 5.0).
- GitHub Actions uses Flutter stable and Java 17 to build a universal release APK.
- The APK build injects the deployed HTTPS Cloud API URL.
- The workflow is intentionally manual-only. Source changes do not automatically trigger an APK build; run it once after a coordinated batch of changes.

To build:
1. Open the repository's Actions tab.
2. Select **Build DOJO WALK APK**.
3. Press **Run workflow**.
4. Download the **DOJO-WALK-APK** artifact after the run succeeds.

The workflow runs Flutter tests, Dart analysis and the release APK build before uploading the artifact.

## Cloud data and sync limitations

- The app is online-only. Normal customer, booking, walk and finance changes are written to Cloud immediately. There is no offline cache or background sync.
- Merge restore adds cloud-only records. Same-ID conflicts keep the local record; field-level conflict resolution is not implemented. Individual delete actions are available for payments and expenses; full JSON backup replacement sends deletion tombstones for any customer, booking, walk or finance record omitted from the selected backup.
- Restore requires a stable cloud dataset while the paginated download is in progress.
- The Cloudflare Worker and D1 database are deployed. The live database currently has an owner account and auth/device records; business records remain empty until data is synced from a phone.

## Device verification still required

A successful CI build does not prove behavior on every Android device. Test the following on the actual phone:
- GPS tracking with the screen locked, battery saver enabled and app resumed after being backgrounded.
- Location permission revoked or Location switched off during a live walk.
- Notification permission and exact-alarm access, including reminders after device reboot.
- Backup export, malformed-file rejection, successful restore and rollback after a simulated storage failure.
- Login, sync and merge restore using real customer, walk, route and finance records.
- Hindi names in generated PDFs; Devanagari font embedding is not yet included.
- Reinstall/update behavior. The current CI release build uses the generated debug signing key, not a permanent production signing key. A later APK may require uninstalling the earlier one before installation.

Android Force Stop, power-off or disabled Location can stop GPS tracking. Screen-off and manufacturer battery-management behavior must be verified on representative devices.
