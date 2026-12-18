#!/usr/bin/env bash
# One-time setup: adds the Android and iPhone project folders around lib/
# and applies the permissions this app needs. Run from this folder:
#   bash setup.sh
set -euo pipefail

ORG="${ORG:-com.imaginedev97}"   # app ID becomes $ORG.one_line_a_day
# Google's TEST AdMob app IDs. Replace with your own before release.
ADMOB_ANDROID="${ADMOB_ANDROID:-ca-app-pub-3940256099942544~3347511713}"
ADMOB_IOS="${ADMOB_IOS:-ca-app-pub-3940256099942544~1458002511}"

if ! command -v flutter >/dev/null; then
  echo "Flutter isn't installed. See https://docs.flutter.dev/get-started/install" >&2
  exit 1
fi

echo "1/5 Creating the Android and iOS folders (your lib/ and pubspec.yaml are kept)…"
flutter create --org "$ORG" --project-name one_line_a_day --platforms android,ios .

rm -f test/widget_test.dart   # Flutter's sample test, not for this app

echo "2/5 Getting packages…"
flutter pub get

echo "   App icon…"
dart run flutter_launcher_icons > /dev/null 2>&1 || echo "   (icon step skipped: run 'dart run flutter_launcher_icons' later)"

echo "3/5 Android: fingerprint support, permissions, minimum version…"
MA=$(find android/app/src/main -name 'MainActivity.kt' | head -1)
if [ -n "$MA" ]; then
  PKG=$(grep -m1 '^package ' "$MA" | sed 's/^package //; s/[[:space:]]*$//')
  sed "s/^package PACKAGE_NAME$/package $PKG/" setup/android/MainActivity.kt > "$MA"
  # Home screen widget
  sed "s/^package PACKAGE_NAME$/package $PKG/" setup/android/OneLineWidget.kt > "$(dirname "$MA")/OneLineWidget.kt"
  cp -R setup/android/res/. android/app/src/main/res/
fi

# Release-build shrinking rules (prevents a crash at start)
cp setup/android/proguard-rules.pro android/app/proguard-rules.pro

MANIFEST=android/app/src/main/AndroidManifest.xml
python3 - "$MANIFEST" "$ADMOB_ANDROID" <<'PY'
import sys
p = sys.argv[1]
admob = sys.argv[2]
s = open(p).read()
perms = [
    "android.permission.INTERNET",
    "android.permission.USE_BIOMETRIC",
    "android.permission.RECORD_AUDIO",
    "android.permission.CAMERA",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
]
add = "".join(f'    <uses-permission android:name="{x}"/>\n' for x in perms if x not in s)
if add:
    i = s.index("<application")
    s = s[:i] + add + "\n    " + s[i:]
# App name under the icon
s = s.replace('android:label="one_line_a_day"', 'android:label="One Line a Day"')
# Don't let Android's own cloud backup copy the vault or keys
if 'android:allowBackup' not in s:
    s = s.replace("<application", '<application android:allowBackup="false" android:fullBackupContent="false"', 1)
# AdMob app ID (the ad SDK crashes at start without it)
if "com.google.android.gms.ads.APPLICATION_ID" not in s:
    i = s.rindex("</application>")
    s = s[:i] + f'        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="{admob}"/>\n    ' + s[i:]
# Home screen widget
if "OneLineWidget" not in s:
    widget = """        <receiver android:name=".OneLineWidget" android:exported="false">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/one_line_widget_info"/>
        </receiver>
"""
    i = s.rindex("</application>")
    s = s[:i] + widget + "    " + s[i:]
# Receivers so scheduled reminders survive a restart
if "ScheduledNotificationReceiver" not in s:
    receivers = """        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
"""
    i = s.rindex("</application>")
    s = s[:i] + receivers + "    " + s[i:]
open(p, "w").write(s)
PY

for G in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$G" ] || continue
  sed -i.bak 's/minSdk = flutter.minSdkVersion/minSdk = 24/; s/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/' "$G" && rm -f "$G.bak"
  # Current plugins (notifications, androidx.core) need Android API 37 to compile against
  sed -i.bak 's/compileSdk = flutter.compileSdkVersion/compileSdk = 37/; s/compileSdkVersion flutter.compileSdkVersion/compileSdkVersion 37/' "$G" && rm -f "$G.bak"
  # Sign every build with the fixed test key in ci/ (stable SHA-1 for Google sign-in)
  if [ -f ci/test-debug.keystore ]; then
  python3 - "$G" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
if "test-debug.keystore" not in s:
    if p.endswith(".kts"):
        block = """
    signingConfigs {
        getByName("debug") {
            storeFile = rootProject.file("../ci/test-debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }
"""
    else:
        block = """
    signingConfigs {
        debug {
            storeFile rootProject.file('../ci/test-debug.keystore')
            storePassword 'android'
            keyAlias 'androiddebugkey'
            keyPassword 'android'
        }
    }
"""
    s = re.sub(r"(\nandroid\s*\{\n)", lambda m: m.group(1) + block, s, count=1)
open(p, "w").write(s)
PY
  fi
  # Use our shrinking rules in release builds
  python3 - "$G" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
if "proguard-rules.pro" not in s:
    kts = p.endswith(".kts")
    line = ('proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")'
            if kts else "proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'")
    s = re.sub(r"(buildTypes\s*\{\s*release\s*\{)", lambda m: m.group(1) + "\n            " + line, s, count=1)
open(p, "w").write(s)
PY
  # Reminders need Java 8+ date APIs on older Androids ("desugaring")
  python3 - "$G" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
kts = p.endswith(".kts")
if "desugar_jdk_libs" not in s:
    flag = "isCoreLibraryDesugaringEnabled = true" if kts else "coreLibraryDesugaringEnabled true"
    s = re.sub(r"compileOptions\s*\{", lambda m: m.group(0) + "\n        " + flag, s, count=1)
    dep = ('    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if kts
           else "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'")
    s = s.rstrip() + "\n\ndependencies {\n" + dep + "\n}\n"
open(p, "w").write(s)
PY
done

# Older plugins compile Kotlin for Java 8 while the app uses Java 11+: allow it.
grep -q "kotlin.jvm.target.validation.mode" android/gradle.properties 2>/dev/null || \
  echo "kotlin.jvm.target.validation.mode=warning" >> android/gradle.properties

echo "4/5 iPhone: fingerprint-change check, notifications, permission messages…"
cp setup/ios/AppDelegate.swift ios/Runner/AppDelegate.swift
PLIST=ios/Runner/Info.plist
if [ -x /usr/libexec/PlistBuddy ]; then
  add_key() { /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PLIST" 2>/dev/null || true; }
  add_key NSFaceIDUsageDescription "Face ID opens your private vault."
  add_key NSMicrophoneUsageDescription "Record a short voice note for today."
  add_key NSCameraUsageDescription "Take a photo or short video for today."
  add_key NSPhotoLibraryUsageDescription "Choose a photo for today."
  add_key GADApplicationIdentifier "$ADMOB_IOS"
  /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName One Line a Day" "$PLIST" 2>/dev/null || true
else
  echo "   (Not on a Mac: add the four keys from README section 'iPhone setup' to $PLIST by hand later.)"
fi

echo "5/5 Checking the code…"
flutter analyze || true

echo
echo "Done. Next: set up Google Drive sign-in (README, step 3), then run:  flutter run"
