# Smart Developer ERP — Employee workspace

Real Laravel API routes require the current backend branch upgrade/laravel-framework, including the token-column migration and machine-only attendance/FCM alert update. No new application database tables or demo data are introduced.

## Existing Windows Flutter checkout

Keep the existing Flutter project and local native scaffold. The validation scaffold used Flutter 3.47.9 / Dart 3.13.7 and the pinned Android local-notification package flutter_local_notifications 21.0.0 (existing Firebase packages remain unchanged). The existing Flutter app's package/application ID is unchanged. Run PowerShell:

```powershell
cd C:\Projects\BlueMarketingEmployeeApp
git -c gc.auto=0 pull --ff-only origin main
flutter pub add 'flutter_local_notifications:21.0.0' 'crypto:^3.0.7'
# For a fresh local scaffold only, retain the existing Firebase/CRM dependencies:
# flutter pub add 'firebase_core:^5.3.0' 'firebase_messaging:^17.2.0' 'url_launcher:^6.3.3' 'file_picker:^13.6.3'
flutter pub get
powershell -ExecutionPolicy Bypass -File .\tools\configure_android_biometrics.ps1
powershell -ExecutionPolicy Bypass -File .\tools\configure_employee_android.ps1
flutter analyze --no-fatal-infos
flutter test
```

If the dependency solver reports an incompatible Flutter version, update the Flutter SDK first. The source uses existing protected token storage and current FilePicker APIs. Default API host remains the previous configured dev.bluemarketing.com.pk; use the explicit staging override below.

Enable Developer options / Wireless debugging on Android, with PC and phone on the same trusted Wi-Fi. Pair/connect using the IP and separate pairing/debug ports displayed by the phone. Visual Studio is not required for Android.

```powershell
$adb = 'C:\Android\Sdk\platform-tools\adb.exe'
& $adb pair <phone-ip>:<pairing-port>
& $adb connect <phone-ip>:<debugging-port>
& $adb devices
flutter devices
flutter run -d <flutter-device-id> --dart-define=API_BASE_URL=https://staging.bluepos.pk
```

Enter the pairing code when prompted. Press **r** (hot reload), **R** (hot restart), or **q** (stop). Native/manifest/dependency changes need full stop and rebuild.

## Server-controlled Android launcher icon

Super Admin can choose the global app launcher icon in the web branding settings. The four bundled choices are the original Smart ERP S/buildings icon (default), ERP Dashboard, Smart Buildings, and ERP Network. The Android app reads GET /api/v1/mobile/app-branding without a user session at cold start, on resume and every two minutes while open. Invalid/missing/offline settings retain the last Android launcher icon. Users need one update to an APK with the four variants; subsequent switches do not require an APK update, reinstall, restart or login. The device must open/resume the app or keep it foregrounded long enough to fetch the setting; a force-stopped/terminated app does not poll. All variants use the same Smart ERP launcher label, package ID and real MainActivity. The Android setup script validates the bundled legacy, round and adaptive density resources, preserves existing native settings, and adds four aliases with one enabled by default. API 33+ applies alias states atomically; older Android enables the replacement before disabling the previous alias. Android launchers control cache and pinned shortcut behavior, so the icon may update after returning home or reopening the app launcher; older pinned shortcuts may need to be re-added. The switch never intentionally signs out, changes the notification channel, disables the real activity or restarts the app. A physical-device acceptance test should verify launcher changes, login/session state and new notification taps on all selected icons.

## Upload-based app customization

Super Admin can publish an internal PNG logo plus High, Medium, Normal
notification tones and an error tone through the web settings (same assets
for web and Android). The actual launcher still switches only between the four
bundled aliases. The logo is shared in splash, login, header and drawer; the
bundled logo is the default fallback. The app downloads current same-origin
HTTPS immutable asset paths with no bearer and no redirects, verifies SHA-256,
MIME and bounded file size, then independently validates and stores them through
the Android bridge in a private no-backup directory. Notification sounds use
digest-named, read-only public tone URIs so Android can play a cached tone while
the app is closed. No private account data is exposed by that provider.
New priority channel IDs are versioned by digest; the app reports only
available native channels in `sound_channels` after authenticated registration,
and the server uses that channel only when the reported ID matches the
published version. Until a device reopens/syncs and registers readiness,
FCM uses default priority channels. User muted/blocked channel settings and
DND remain authoritative. Explicit reset restores defaults; failed/malformed
fetches retain last verified media. Rebuild once to install this capability;
subsequent approved logo/tone uploads don't require APK upgrades.

## Machine attendance
Employee attendance is read-only in the mobile app. The dashboard and monthly directory show actual machine-recorded in/out times, record status, counts and history. The employee cannot create a self-punch in the app, even against an outdated server response that exposes old self-punch flags.

## App lock, recent notifications and complete logout

A successful login saves the Laravel Sanctum bearer in platform secure storage.
Closing, removing from recents, backgrounding or choosing **Lock app** in the
drawer/Settings removes the bearer from the live API client, clears profile
and route state, and presents the locked sign-in screen on reopen. The saved
bearer is not used to read employee data until explicit opted-in fingerprint/
face verification, or a fresh credential-authenticated sign-in with the server.
The notification registration remains active during the lock; a trusted FCM
display alert may reach the private Android tray. Tapping keeps only an opaque
inbox lookup hint until unlock; the row is verified with current permissions.
Native file chooser/biometric/permission dialogs do not interrupt a selected
upload or unlock. The initial brand reveal lasts 3.9 seconds (previous 1.95),
with reduced-motion support.

**Sign out** is a separate complete logout: online revocation (or an already
unauthorized response) blocks new registration, revokes the current bearer,
clears Firebase registration/local tray and discards pending taps. It also
works from the lock screen; a connection failure does not falsely claim
sign-out. An in-flight notification accepted by Android/FCM before revocation
cannot be recalled. Reopening after complete sign-out requires actual credentials
or prior opt-in fingerprint/face. Turning off biometrics deletes saved passwords.

## Android notification channels (foreground without Firebase)
The configuration script installs the user-approved S/buildings launcher artwork (legacy and Android adaptive icons), uses the exact home-screen label **Smart ERP**, and preserves the full in-app Smart Developer ERP title. It also sets Android notification permission and vibration, an opaque white system notification icon, and core-library desugaring required by flutter_local_notifications 21.0.0. The existing Android application ID, JDK and generated scaffold stay unchanged. Android compile SDK 36 must be installed; this does not require Android 36 on the phone. Stop and rebuild the app after the script; hot reload cannot apply native Gradle/manifest changes.

Android retains the legacy **Smart Developer ERP alerts** channel (ID `smart_developer_erp_alerts`) and adds version-2 High, Medium and Normal priority channels (`smart_developer_erp_priority_high`, `smart_developer_erp_priority_medium`, `smart_developer_erp_priority_normal`). High/medium are heads-up capable, normal uses default system importance. The app resolves existing internal Android notification tones, selects distinct priority tones where available, and respects channel controls, volume, DND and silent mode. Device registration sends `notification_channel_version: 2` after local channels exist; legacy server/provider clients keep the old fallback channel. The real inbox is fetched when the private Pusher event arrives or every 25 seconds. A baseline prevents an old-inbox flood at sign-in/project switch/resume. New unread revisions produce system notifications in the foreground; a batch is represented by its highest-priority item and count. The same revision from Firebase and polling/Pusher is deduplicated. Taps resolve only actual authorized inbox/target records after authentication/biometrics. The notification title and concise plain-text description are taken from an authenticated inbox row (or, on a version-2 registered device, the server-authorized FCM notification). Android PRIVATE visibility and device lock-screen policy protect previews; pending-intent data remains opaque lookup IDs and revision, never the raw row. Complete sign-out clears system tray notifications and unregisters push; locking preserves the binding.

In phone Settings > Apps > Smart Developer ERP > Notifications enable app notifications, channel sound/default tone, floating/heads-up notifications and vibration. On Redmi/MIUI also allow the channel to show floating/lock-screen alerts and allow background activity/autostart if appropriate for this work app. Device mute, DND, volume, Android force-stop and vendor battery restrictions still apply; an app cannot override user settings. Without Firebase, foreground alerts work; the app does not pretend polling continues while it is closed.

## Firebase Console and background/closed-app notifications
1. In [Firebase Console](https://console.firebase.google.com/), select your `smart-developer-erp` project. Under Project settings > General > Your apps register/select the **Android** app using the existing exact package/application ID `com.bluemarketing.bluemarketing_employee`. Do not change applicationId. Download the app configuration `google-services.json`.
2. Put that Android configuration file in `C:\Projects\BlueMarketingEmployeeApp\android\app\google-services.json`. Never place a server service-account private key in Android. The app config is intentionally ignored by Git. From local PowerShell:
```powershell
cd C:\Projects\BlueMarketingEmployeeApp
flutter pub add 'flutter_local_notifications:21.0.0' 'crypto:^3.0.7'
powershell -ExecutionPolicy Bypass -File .\tools\configure_employee_android.ps1 -EnableFirebase
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter devices
flutter run -d <flutter-device-id> --dart-define=API_BASE_URL=https://staging.bluepos.pk --dart-define=ENABLE_FIREBASE_PUSH=true
```
The script checks the JSON's exact Android package against applicationId before changing Gradle, enables the Google Services plugin, and sets channel/icon/permissions. It supports Flutter's declarative Kotlin/Groovy Gradle scaffold. If the scaffold uses legacy Gradle plugin syntax, follow Firebase's Android Google Services setup rather than replacing native project files. For this Android-only build the native default Firebase app is read by `Firebase.initializeApp()`; no additional Dart Firebase options file is necessary.

3. In Firebase/Google Cloud for the same project enable Firebase Cloud Messaging HTTP v1. In Firebase Project settings > Service accounts > Generate new private key (administrator only), download the **separate private server service-account JSON**. Securely transfer it over SFTP/SSH to the existing Hostinger host outside public_html and restrict access. Example server path:
```bash
mkdir -p "$HOME/sde-private"
chmod 700 "$HOME/sde-private"
# Securely transfer the private key to $HOME/sde-private/firebase-service-account.json first.
chmod 600 "$HOME/sde-private/firebase-service-account.json"
```
Do not email/chat/commit the private key or put it in Android or a public directory. Edit the deployed Laravel .env (only the intended server target) with these exact keys and its actual absolute path:
```dotenv
MOBILE_PUSH_ENABLED=true
MOBILE_PUSH_SERVICE_ACCOUNT_FILE=/home/YOUR_HOSTINGER_USER/sde-private/firebase-service-account.json
```
Run Laravel `php artisan optimize:clear`, `php artisan config:cache` and `php artisan queue:restart`. Verify that the existing queue consumer handles the default queue if QUEUE_CONNECTION is asynchronous; do not start duplicate workers. The server sends notification+data FCM messages on the negotiated priority channel; existing app versions receive the legacy generic channel. Version-2 messages have bounded title/description and PRIVATE visibility; data remains lookup-only plus allowlisted priority. Confirm the deployed backend is current before testing; the PHP mocked FCM tests do not substitute for real provider credentials. Use only the intended host in the app and log out before switching hosts.

4. Open the rebuilt app with the explicit Firebase flag, sign in, and grant OS notification permission if prompted. Test a real web-created task assignment while the app is foreground, then home/background, then removed from recent apps (not force-stopped). Each should create an Android system tray alert, with the actual title and concise description for version-2 devices, and sound/vibration/heads-up according to priority and the channel/device settings. Open the alert in the signed-in app (or explicitly sign in if logged out) to verify the actual authorized row. Check denied/revoked access, old inbox baseline, logout, and retry behavior. Firebase delivery on a real phone is not established until this end-to-end device test succeeds.

## Device acceptance checklist
- Login, recent account selection, fingerprint unlock, selected-project display, animated tabs, branding and More menu preserving permitted modules.
- Dashboard counts against web. Tasks: search/filters/pagination, timer start/pause/stop/manual idempotency and running-task guard, live elapsed HH:mm:ss and final-24-hour countdown in list/detail/dashboard (terminal state and Pakistan deadline boundary), completion note/evidence and overdue reason; execution history and web parity.
- Attendance: actual monthly recorded/open/completed summary, machine-recorded in/out history, other-project display, and no mobile check-in/out actions.
- Leads: scoped overdue/today filters and real status/priority, edit, phone dialer, future PKT follow-up and structured activity with optional PDF/JPG/PNG attachment. Observer permission denial.
- Notifications: web assignment produces a priority-aware native heads-up/tray alert with the authenticated title, concise description and sound (within 25 seconds without FCM, or promptly on FCM), Pusher/FCM duplicates do not re-alert, login does not flood previous unread rows, tap is authenticated, sign out clears tray, background and terminated after Firebase setup.
- Shared confirmation, toast, validation red border/shake, device feedback, animation and loading/duplicate submission guards.
- Existing More modules: stock, labour, reports, approvals. Test authorized submissions only on staging.

## Own profile and supervised project views

Settings edits **the signed-in account only**, never the employee selected in
the directory. Authenticated multipart POST `profile` edits `name`, required
`gender` (male/female/other), `phone_number` and optional `avatar`. The picker
shows a square crop with drag/zoom, reset, confirm or cancel. Supported JPG, PNG
and WebP images up to 32 MiB input are safely decoded at bounded resolution,
re-encoded as square PNG without original metadata and reduced to ≤5 MiB before
upload. The server separately validates final MIME, size and dimensions.
Email is read-only. The
profile response updates all visible names/avatars; only the authorized,
same-HTTPS-origin `profile/avatar` route receives bearer authentication. The
avatar cache is in the current API client/session and invalidated on edits,
session switch and logout; no external avatar URL receives the bearer.

Password change uses POST `profile/password` with current password, new
password and confirmation. Changing it leaves the current bearer intact and
revokes other mobile sessions on the server. Before submitting, the old
credential of this account alone is removed from its device biometric vault,
so even an interrupted request cannot reuse an outdated password; other
remembered account credentials are unchanged. The user can opt in again at
their next password login with existing biometric consent. No password is
displayed or saved in plaintext, and local form values are disposed.

Only literal server-issued `supervision.tasks/attendance/crm: true` enables
the corresponding admin employee views, and `can_switch_project` determines
the authorized project switcher. GET `employees?project_id=...` returns the
server-authorized directory with search and pagination. The selected
`employee_id` is sent only on authorized GET dashboard, tasks, task summary
and detail, employee attendance and CRM list/summary/detail/history calls.
Where supervision is not available the module remains personal; while an
individual employee is selected, unauthorized modules are hidden/disabled.
The all-project attendance view uses the server's real aggregate and
employee-named history, not individual machine check-in/out or calendar
claims. Mutation endpoints never send the selected employee ID: permissions and
real-user identity are enforced on the server. Project or employee scope
switch resets list/summary/detail cache identity, and an older pending response
cannot render under the new filter. Notification inbox remains the signed-in
user's own authorized records. No extra database table or native dependency.

Drawer now uses a Navigator-owned, dismissible glass route (480 ms open and
close with shape morph and stagger) and supports barrier tap, swipe-to-close,
Android back, and reduced motion. Name and Smart Developer ERP each occupy
one line with a full-name tooltip/ellipsis if necessary; the X is removed.
