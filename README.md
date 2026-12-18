# One Line a Day

Write one line a day, with an optional voice note, photo or 10-second video.
Each entry is sealed until the same date next year. The vault opens with
your fingerprint, everything is encrypted on the phone, and an encrypted
backup goes to your own Google Drive.

Built with Flutter, so one codebase runs on Android and iPhone.

> **Important:** this code was written without a Flutter SDK available to
> compile it, so it has **not been built or run yet**. Expect `flutter analyze`
> to flag a few small issues (a renamed parameter, a version mismatch) that
> need a quick fix the first time. The structure, logic and security design
> are complete.

---

## What's in version 0.1

| Screen | What it does |
|---|---|
| Splash | Logo and tagline, then setup or unlock |
| Choose backup | Google Drive or this phone only (iCloud, Dropbox and OneDrive are shown as "coming soon"), plus Wi-Fi-only and include-video switches. Also has "New phone? Restore my vault" |
| Lock your vault | Checks a fingerprint is set up, makes the vault key and (with Google Drive) backs it up |
| Unlock | Fingerprint only (not the phone PIN). After a new fingerprint is added: the phone PIN, once |
| Restore | New phone: sign in to the same Google account and everything comes back |
| Today | One line (120 characters max), voice note (10 seconds max), photo, video (10 seconds max), then **Seal** |
| Vault | Month calendar (sealed, open, missed), streak, and a banner when a memory unlocks today |
| Reveal | The old line, photo, video and voice note, a small insight, and **this day in other years** |
| Break the seal | Fingerprint, then a 24-hour wait you can cancel. Opens marked "opened early" |
| Your data | Storage used, backup switch and "Back up now", change backup, **reminder time**, **export everything** as a .zip, **delete everything** |
| Notifications | Evening "One line for today?" (skipped once today is sealed), and a 9:00 alert on days a memory opens. They never show what you wrote |

### How the security works

- A random 256-bit **master key** encrypts every entry and file (AES-256-GCM).
- The master key sits in the phone's secure storage (Android Keystore / iOS
  Keychain) and is only loaded after a fingerprint check. The app locks
  itself as soon as it goes into the background.
- **No words to remember.** With Google Drive backup, the encrypted files
  *and* a copy of the master key (`key.bin`) go to the Drive's hidden **app
  data folder**: other apps can't see it and it doesn't clutter the Drive.
  A new phone signs in to the same Google account and everything comes back.
  Trade-off: someone with full access to the user's Google account could
  in principle read the backup. With "this phone only", the key never
  leaves the phone (and a lost phone means a lost vault).
- Storage counts against the user's own Drive, so the backup costs you
  nothing to run.
- **Anti-cheating:** sealed memories open based on the time from a server,
  counted forward with a timer that ignores the phone's clock. Changing the
  phone's date doesn't open anything early. Offline, sealed memories just
  wait until the phone is back online.
- Android's own automatic backup is switched off for this app, so the
  vault can't leak through it.
- **New fingerprint = locked vault:** if anyone adds a fingerprint (or face)
  to the phone, the app notices and asks for the **phone's PIN** (never a
  fingerprint) before opening, then trusts the new set. On Android this uses
  a Keystore key that Android itself destroys when fingerprints change, and
  the system PIN-only screen. On iPhone it compares Face ID / Touch ID's
  enrolment state (iPhone has no PIN-only check, so the normal device check
  is used). On iPhone it compares Face ID / Touch
  ID's enrolment state. The code is in `setup/android/MainActivity.kt` and
  `setup/ios/AppDelegate.swift`, and `setup.sh` copies it into place.

---

## 1. Install the tools (once)

1. Install **Flutter**: https://docs.flutter.dev/get-started/install
2. For Android: install **Android Studio** and let it set up an Android SDK.
3. For iPhone: you need a **Mac with Xcode**.
4. Check everything with `flutter doctor`.

## 2. Create the project

Unzip this folder, open a terminal in it, and run:

```bash
bash setup.sh
```

This adds the `android/` and `ios/` folders around the code and applies the
settings the app needs:

- fingerprint support on Android (`FlutterFragmentActivity`)
- permissions for the microphone, camera, internet and biometrics
- minimum Android version 6.0 (API 23)
- Android's automatic backup switched off
- iPhone permission messages (only when run on a Mac)

To use your own app ID (recommended before publishing), run it like this
instead: `ORG=uk.yourname bash setup.sh`

On **Windows**, run it in Git Bash or WSL, or do the steps in the script by
hand.

## 3. Set up Google Drive sign-in (about 15 minutes)

APKs built by GitHub use a fixed test key. See **docs/google-drive-setup.md** for the exact package name and SHA-1 to register.


1. Go to https://console.cloud.google.com and create a project.
2. **APIs & Services → Library**: enable **Google Drive API**.
3. **APIs & Services → OAuth consent screen**: choose "External", fill in the
   app name and your email, and add the scope `.../auth/drive.appdata`. While
   testing, add your own Google account as a **test user**.
4. **Credentials → Create credentials → OAuth client ID**:
   - **Android:** package name `com.imaginedev97.one_line_a_day` (or yours), plus
     the SHA-1 fingerprint. Get the SHA-1 with
     `cd android && ./gradlew signingReport` and copy the one for `debug`.
   - **iOS:** bundle ID from Xcode. Then add to `ios/Runner/Info.plist`:
     `GIDClientID` (the iOS client ID), and a URL scheme set to the
     *reversed* client ID (`com.googleusercontent.apps.…`).
5. No `google-services.json` file is needed for Drive-only sign-in.

If you skip this step, the app still works with **"This phone only"**.

## 4. Run it on your phone

- Android: turn on Developer options and USB debugging, plug the phone in,
  and run `flutter run`.
- iPhone: open `ios/Runner.xcworkspace` in Xcode once to choose your signing
  team, then run `flutter run`.

### Testing without waiting a year

Every GitHub build also makes a **quick-test APK** (artifact
`one-line-a-day-QUICK-TEST-apk`): memories open 2 minutes after sealing and
"break the seal" waits 1 minute. It shows a "QUICK TEST BUILD" label on the
Today screen. Never give that one to real users. Locally:
`flutter run --dart-define=QUICK_SEAL=true`. See **docs/testing-on-your-laptop.md**.

Run the logic tests with `flutter test`.

---

## iPhone setup (if setup.sh didn't run on a Mac)

Add these to `ios/Runner/Info.plist`:

```xml
<key>NSFaceIDUsageDescription</key><string>Face ID opens your private vault.</string>
<key>NSMicrophoneUsageDescription</key><string>Record a short voice note for today.</string>
<key>NSCameraUsageDescription</key><string>Take a photo or short video for today.</string>
<key>NSPhotoLibraryUsageDescription</key><string>Choose a photo for today.</string>
```

On iPhone, "fingerprint" means Face ID or Touch ID, whichever the phone has.

---

## Project layout

```
lib/
  main.dart                  app start, auto-lock when backgrounded
  theme.dart, widgets.dart   colours and shared UI pieces
  models/entry.dart          one day's memory and the sealing rules
  services/
    crypto_service.dart      master key, encryption, key backup for restore
    vault_service.dart       save / seal / open / export / delete / backup queue
    drive_backup.dart        Google Drive app-data folder upload and restore
    trusted_clock.dart       server time, so clock changes can't cheat
    auth.dart                fingerprint check
    biometric_guard.dart     notices when fingerprints change
    reminders.dart           evening reminder and unlock alerts
    settings.dart            small non-secret preferences
  screens/                   one file per screen
test/entry_test.dart         tests for the sealing rules
setup/android, setup/ios     native code that setup.sh copies in
```

---

## Known gaps (next steps)

1. **iCloud, Dropbox and OneDrive** backups (Google Drive only for now).
2. **Home screen widget.**
3. **Year in review** book (PDF).
4. **Video size:** clips are capped at 10 seconds but not compressed further.
5. **Fixed signing key** for builds, so Google Drive sign-in works in APKs
   built by GitHub.
6. Package versions are pinned to known APIs. Upgrade them one at a time
   with `flutter pub outdated`.
7. Before publishing: your own app ID, an app icon, a privacy policy (the
   Play Store and App Store both require one), and Google's OAuth app
   verification for the Drive scope.
