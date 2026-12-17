#!/usr/bin/env bash
# Runs on the GitHub Android emulator. Saves everything to results/.
set -u
PKG=com.example.one_line_a_day
mkdir -p results
status=0

shot() { adb exec-out screencap -p > "results/$1.png" 2>/dev/null || true; }

echo "== 1. Automated walkthrough (debug build, fake fingerprint) =="
flutter test integration_test/app_test.dart -d emulator-5554 > results/walkthrough.txt 2>&1 || status=1
shot 0-walkthrough-end
tail -60 results/walkthrough.txt

echo "== 2. The real APK, as a user would open it =="
adb uninstall "$PKG" > /dev/null 2>&1 || true
adb install -r apk/app-release.apk > results/install.txt 2>&1 || status=1
cat results/install.txt
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 1.2; shot 1-splash
sleep 5;   shot 2-backup-choice
# Tap "This phone only", then the bottom button
adb shell input tap 540 1590; sleep 1; shot 3-phone-only-picked
adb shell input tap 540 2180; sleep 4; shot 4-after-continue
sleep 6; shot 5-later
adb logcat -d > results/logcat.txt
grep -E "FATAL EXCEPTION|AndroidRuntime|E/flutter|Unhandled Exception" -A12 results/logcat.txt > results/errors.txt || true
adb shell dumpsys window | grep -E "mCurrentFocus" > results/focus.txt || true
adb shell wm size > results/screen-size.txt || true

echo "== errors =="; head -80 results/errors.txt
exit $status
