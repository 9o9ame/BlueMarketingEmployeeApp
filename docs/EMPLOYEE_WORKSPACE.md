# Smart Developer ERP — Employee workspace

Real Laravel API routes require backend branch upgrade/laravel-framework at 015615bc or later, including the token-column migration. No new application database tables or demo data are introduced.

## Existing Windows Flutter checkout

Keep the existing Flutter project and local native scaffold. The validation scaffold used Flutter 3.50.4 / Dart 3.14.4 and these resolved dependencies: http 1.7.0, flutter_secure_storage 11.2.0, local_auth 3.0.4, firebase_core 5.3.0, firebase_messaging 17.2.0, url_launcher 6.3.3 and file_picker 13.6.3. The existing Flutter app's package/application ID is unchanged. Run PowerShell:

```powershell
cd D:\Projects\BlueMarketingEmployeeApp
git -c gc.auto=0 pull --ff-only origin main
flutter pub add 'firebase_core:^5.3.0' 'firebase_messaging:^17.2.0' 'url_launcher:^6.3.3' 'file_picker:^13.6.3'
flutter pub get
powershell -ExecutionPolicy Bypass -File .\tools\configure_android_biometrics.ps1
powershell -ExecutionPolicy Bypass -File .\tools\configure_employee_android.ps1
flutter analyze --no-fatal-infos
flutter test
```

If the dependency solver reports an incompatible Flutter version, update the Flutter SDK first. The source uses existing protected token storage and current FilePicker APIs. Default API host remains the previous configured dev.bluemarketing.com.pk; use the explicit staging override below.

Enable Developer options / Wireless debugging on Android, with PC and phone on the same trusted Wi-Fi. Pair/connect using the IP and separate pairing/debug ports displayed by the phone. Visual Studio is not required for Android.

```powershell
$adb = 'D:\Android\Sdk\platform-tools\adb.exe'
& $adb pair <phone-ip>:<pairing-port>
& $adb connect <phone-ip>:<debugging-port>
& $adb devices
flutter devices
flutter run -d <flutter-device-id> --dart-define=API_BASE_URL=https://staging.bluepos.pk
```

Enter the pairing code when prompted. Press **r** (hot reload), **R** (hot restart), or **q** (stop). Native/manifest/dependency changes need full stop and rebuild.

## Notifications & Firebase
Private Pusher wakeup and 25-second fallback sync use authorized notification reads. Inbox/read state works without Firebase. For closed-app FCM:
1. Configure the existing Android application ID in Firebase, use official FlutterFire Android Gradle setup and install the native google-services.json locally. Do not commit keys or service-account credentials.
2. Enable FCM HTTP v1, configure backend MOBILE_PUSH_ENABLED=true and MOBILE_PUSH_SERVICE_ACCOUNT_FILE outside public_html, cache config and ensure real queue workers run.
3. Run the Flutter command above with --dart-define=ENABLE_FIREBASE_PUSH=true; accept notification permission. Generic OS notification taps fetch the authorized row and target; if another project is selected, switch to it and open its inbox. Logout unregisters token and revokes auth.
4. Real device and configured FCM delivery, biometrics, Wi-Fi debugging and Android audio behavior are separate acceptance tests. Native sound respects device volume and silent settings. Error feedback uses the Android system click plus haptics (system alert on other platforms), and no new audio asset is generated. The backend currently uses FCM registration tokens, so the token API is intentional despite newer package deprecation messages.

## Device acceptance checklist
- Login, recent account selection, fingerprint unlock, selected-project display, animated tabs, branding and More menu preserving permitted modules.
- Dashboard counts against web. Tasks: search/filters/pagination, timer start/pause/stop/manual idempotency and running-task guard, completion note/evidence and overdue reason; execution history and web parity.
- Attendance: monthly recorded/open/completed summary, history and check in/out, one-cycle and other-project guard.
- Leads: scoped overdue/today filters and real status/priority, edit, phone dialer, future PKT follow-up and structured activity with optional PDF/JPG/PNG attachment. Observer permission denial.
- Notifications: web assignment reaches app, app status action reaches web; read/unread/read-all parity, authorized tap, revoked access, project switch and logout. Foreground, background, terminated after Firebase setup.
- Shared confirmation, toast, validation red border/shake, device feedback, animation and loading/duplicate submission guards.
- Existing More modules: stock, labour, reports, approvals. Test authorized submissions only on staging.
