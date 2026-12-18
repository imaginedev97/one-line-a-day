# Testing One Line a Day on your laptop

You don't need to build anything. You'll run a virtual Android phone (an
"emulator") on your laptop and install the APK that GitHub builds.

**Time:** about 30 minutes to set up, then about 45 minutes to work through the checklist.

---

## 1. Set up the virtual phone (once)

1. Install **Android Studio** (free): https://developer.android.com/studio
2. Open it, choose **More Actions › Virtual Device Manager › Create device**.
3. Pick **Pixel 8** (or any phone), then a system image with **Google Play**
   (the Play Store icon), Android 14 or newer. Finish.
4. Press ▶ to start it. A phone appears on your screen.

Your laptop needs virtualisation switched on (it usually is). If the emulator
won't start, Android Studio will say what's missing.

### Give the virtual phone a PIN and a fingerprint

The app needs a fingerprint, and the emulator can fake one:

1. On the virtual phone: **Settings › Security & privacy › Device unlock ›
   Screen lock** → choose **PIN**, and set one (e.g. 1111).
2. Then **Fingerprint Unlock › Add fingerprint**. When it asks you to touch
   the sensor, open the emulator's **⋯ (Extended controls) › Fingerprint**
   and press **Touch sensor** a few times until it's done.
3. From now on, whenever the app asks for your fingerprint: **⋯ › Fingerprint ›
   Touch sensor**. To fake a *wrong* finger, pick a different finger in the
   list and touch.

### Sign in to Google (for Drive and ads)

On the virtual phone: **Settings › Passwords & accounts › Add account ›
Google**, and sign in with the account you added as a **test user** in Google
Cloud (see `docs/google-drive-setup.md`).

---

## 2. Get the APKs

From the latest green run in the repository's **Actions** tab, download both:

- **one-line-a-day-apk**: the normal app
- **one-line-a-day-QUICK-TEST-apk**: memories open **2 minutes** after
  sealing, and "break the seal" waits **1 minute**. Use this one for most testing.

Unzip them. To install, **drag the .apk file onto the emulator window**.
Only one can be installed at a time (they share an app ID). To switch,
uninstall first: hold the app icon, then App info › Uninstall.

---

## 3. Checklist

Tick these off with the **quick-test APK** unless it says otherwise.

### First launch
- [ ] Splash: "Personal media. Not social media."
- [ ] Three onboarding screens, Next and Skip work
- [ ] Choose **Google Drive** → the Google sign-in appears → linked
- [ ] Lock your vault → **Open my vault** → fingerprint (⋯ › Fingerprint › Touch)
- [ ] A one-time tip about 2-Step Verification appears

### Writing and sealing
- [ ] The keyboard is ready; a writing prompt shows in the empty box
- [ ] Voice note: allow the microphone, record, play back (uses your laptop mic)
- [ ] Photo: the emulator camera shows a test scene; take one
- [ ] Video: record a short clip
- [ ] "Remind me on…" switch: on by default
- [ ] **Seal** → pop-up the first time → wax seal animation and vibration
- [ ] Next time, the button says **Hold to seal**, and a quick tap just tells you to hold

### Today's game
- [ ] Game card appears after sealing → Play → tiles, vibration on taps
- [ ] Score shows on Today: "you remembered N tiles"
- [ ] **Play again: watch a short video** → a Google test ad → extra go with a different pattern
- [ ] Afterwards: "One more go tomorrow"

### Opening memories (quick-test APK)
- [ ] Wait 2 minutes → the vault calendar shows today as open (green dot) → tap → **unseal animation**
- [ ] Settings › Testing › **Add test memories** → back to Today → "A memory unlocked today" banner
- [ ] Reveal: warm italic text, "This day in other years", **Beat it?** replays that day's game
- [ ] Press and hold a sealed day in the vault → "Opens on…, in N days"
- [ ] Sealed day → **Break the seal** → fingerprint → countdown → **Keep it sealed** works
- [ ] A sealed test memory from 6–12 months ago → **Watch an ad to open now** → opens, marked "opened early"

### Missed yesterday
- [ ] Change the emulator's date to tomorrow (Settings › System › Date & time,
      turn off automatic) and reopen the app → "Missed yesterday?" card → add a line.
      Turn automatic time back on afterwards.

### Privacy and security
- [ ] Press the square (recent apps) button: the app preview is **blank**
- [ ] Try a screenshot inside the vault: blocked
- [ ] Settings › Privacy › Block screenshots off → screenshots work again
- [ ] **New fingerprint:** add a second fingerprint in the phone's Settings, reopen
      the app → it asks for your **phone PIN** (not a fingerprint) → then opens
- [ ] Leave the app and come back → it asks for the fingerprint again

### Backup and restore
- [ ] Settings › Backup drives: "Linked · your email", **Back up now** works
- [ ] **Restore test:** uninstall the app, reinstall, go to the backup screen ›
      "New phone? Restore my vault…" → sign in → memories are back
- [ ] Unlink Drive → warning; link again works

### Reminders (normal APK is fine)
- [ ] Settings › Reminders: set the evening reminder for 2 minutes from now → notification arrives
- [ ] Notifications never show what you wrote

### Your data
- [ ] **Export everything** → share sheet with a .zip (save it to Files to check)
- [ ] **Year in review** → PDF with your opened memories (open it from Files)
- [ ] **Delete my vault for good** → type DELETE → fingerprint → back to the splash screen

### Home screen widget
- [ ] Long-press the home screen › Widgets › One Line a Day → add it
- [ ] Shows "One line for today?" before sealing, "Today is sealed" after
- [ ] Tapping it opens the app

---

## 4. When something's wrong

Note **what you did**, **what you expected** and **what happened**, and take a
screenshot (⋯ › camera icon in the emulator; turn off Block screenshots first).
Send them back and it'll get fixed.

## Things the emulator can't really test

- A real fingerprint sensor, and how the vibrations feel. Try those on a real phone at the end.
- iPhone: needs a Mac with Xcode (the app isn't built for iPhone yet).
