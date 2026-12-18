# Google Drive backup: one-time setup

APKs built by GitHub are signed with a fixed **test key** (`ci/test-debug.keystore`),
so Google always recognises the app. Register that key once in Google Cloud:

| Field | Value |
|---|---|
| Package name | `com.imaginedev97.one_line_a_day` |
| SHA-1 | `64:76:D1:6C:BE:FF:52:28:32:D0:86:93:E9:E3:3E:3C:1C:91:A3:90` |

## Steps (about 15 minutes)

1. Go to https://console.cloud.google.com and create a project (e.g. "One Line a Day").
2. **APIs & Services → Library**: search for **Google Drive API** and click **Enable**.
3. **APIs & Services → OAuth consent screen** (or "Google Auth Platform"):
   - User type: **External**
   - App name, support email, developer email: yours
   - **Scopes / Data access**: add `https://www.googleapis.com/auth/drive.appdata`
   - **Test users / Audience**: add your own Google account (and any testers)
4. **Credentials → Create credentials → OAuth client ID**:
   - Application type: **Android**
   - Package name and SHA-1: from the table above
5. **Credentials → Create credentials → OAuth client ID** again:
   - Application type: **Web application**, name it "One Line a Day web" (no URLs needed)
   - Copy its **Client ID** (ends in `.apps.googleusercontent.com`)
6. Put that Web client ID into the app: in GitHub, open `lib/config.dart`, click
   the pencil (edit), and change the last line's `defaultValue: ''` to
   `defaultValue: 'YOUR-ID.apps.googleusercontent.com'`. Commit. GitHub builds a
   new APK by itself. (Or send the ID to Claude to do it.)
7. Install the new APK and tap **Settings › Backup drives › Link**.

Why two client IDs? Google's current Android sign-in checks the app with the
Android ID (package + SHA-1) and issues the sign-in for the Web ID. Both are free.

## Important

- This test key is in a **public** repository, which is fine for testing (Android's own
  debug keys work the same way). **Never publish to the Play Store with it.**
- For the Play Store you'll create a private upload key, and Google Play gives the app
  its own signing key. Add the **Play app signing SHA-1** (Play Console → Setup → App
  signing) as a second Android OAuth client in Google Cloud.
- If you change the app ID from `com.imaginedev97…`, update the package name here too.
- While the consent screen is in "Testing", only the test users you added can link Drive.
