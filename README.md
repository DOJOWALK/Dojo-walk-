# Walk Manager Pro

A bilingual Hindi/English Flutter Android app for managing dog-walking customers, recurring schedules, active walks and walk history.

## Implemented in the current source
- Hindi and English interface with device-language detection and saved override.
- System, Light and Dark appearance settings.
- Orange Material 3 app theme.
- Persistent customer profiles with unique IDs, contact/address, pet details, fees, notes and weekly walk preferences.
- Stop and rejoin customer service without deleting the profile.
- Seven-day recurring schedule preview.
- Start/finish walk session, elapsed-time display, saved history and notes.
- Persistent active-walk state and an in-app live-walk return strip.

## Still to implement and verify
- Android foreground location service and background GPS tracking.
- Route capture, distance calculation and OpenStreetMap route display.
- SQLite migration/backup and data export.
- WhatsApp walk report sharing and notification scheduling.
- Full device testing, accessibility review and release signing.

The current walk timer records a session, but it does **not** yet claim GPS route or distance tracking.

## Build APK
The GitHub Actions workflow is **manual-only**. It does not run on pushes.
1. Open the repository's Actions tab.
2. Select **Build Walk Manager Pro APK**.
3. Press **Run workflow**.
4. Download the `WalkManagerPro-APK` artifact when the run completes.

The workflow generates Android platform files, installs Flutter dependencies and builds a release APK on GitHub-hosted Linux.
