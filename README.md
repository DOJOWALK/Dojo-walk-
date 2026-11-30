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
- OpenStreetMap route view for saved walks with GPS points, start/end markers and route polyline.
- JSON backup export and restore for customers, walk history, active walk, payments and expenses.
- In-app notification center showing active walk, upcoming 7-day walk reminders and recent completed walks.
- Free Android local notifications without Firebase/OneSignal: a reminder 30 minutes before each scheduled walk and a missed-start alert 1 minute after the scheduled time if the walk has not started. Today's missed walks can also trigger an alert when the app is reopened.
- Notification permission request and Android reboot/package-update receivers are configured in the manual APK workflow. Settings includes a permission button; the 1-minute missed-start alert uses exact alarms, so Android may ask the user to allow Alarms & reminders access.
- Persistent active-walk state and an in-app live-walk return strip.

## Still to implement and verify
- Build verification and real-device testing of Android foreground GPS while the screen is locked (including battery-optimization behavior across phone brands).
- Build verification and real-device validation of scheduled local notifications, notification permission, reboot rescheduling and battery restrictions.
- Full route replay/navigation polish and deeper financial integration.
- Full device testing, accessibility review and release signing.

The source now includes Geolocator-based location streaming with an Android foreground notification, location permissions configured in the manual build workflow, GPS point persistence and approximate distance accumulation. This is **not yet build-verified or device-tested**. Background behavior can vary by Android version and manufacturer battery controls. Force-stopping the app or swiping it away may terminate tracking; screen-off tracking must be verified on the target phone. Do not treat GPS capture as production-ready until that test passes.

## Build APK
The GitHub Actions workflow is **manual-only**. It does not run on pushes.
1. Open the repository's Actions tab.
2. Select **Build Walk Manager Pro APK**.
3. Press **Run workflow**.
4. Download the `WalkManagerPro-APK` artifact when the run completes.

The workflow generates Android platform files, installs Flutter dependencies and builds a release APK on GitHub-hosted Linux.


### First-launch permission setup
- On app launch, Walk Manager Pro shows a guided permission checklist for GPS location, notifications, and Android Alarms & reminders.
- Each item displays its current permission status and a button to open the relevant Android permission prompt or system settings.
- Users can refresh the status after returning from Android Settings. They can continue without granting every permission, but the related GPS or alert features will be unavailable.
- Background location is not requested continuously: the live walk uses a foreground location service while a walk is active.
