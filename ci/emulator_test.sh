#!/usr/bin/env bash
# Runs on the GitHub Android emulator. Saves everything to results/.
set -u
PKG=com.imaginedev97.one_line_a_day
mkdir -p results
status=0

shot() { adb exec-out screencap -p > "results/$1.png" 2>/dev/null || true; }

# Tap the on-screen element whose label contains the given text.
tap_text() {
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml > /dev/null 2>&1
  local xy
  xy=$(python3 - "$1" <<'PY'
import re, sys
want = sys.argv[1].lower()
xml = open("/tmp/ui.xml", encoding="utf-8", errors="ignore").read()
for node in re.findall(r"<node [^>]*>", xml):
    label = " ".join(re.findall(r'(?:text|content-desc)="([^"]*)"', node)).lower()
    m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    if want in label and m:
        x1, y1, x2, y2 = map(int, m.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
)
  if [ -n "$xy" ]; then
    echo "tap '$1' at $xy"; adb shell input tap $xy
  else
    echo "could not find '$1' on screen"; cp /tmp/ui.xml "results/ui-missing-$(echo "$1" | tr ' ' '-').xml" 2>/dev/null || true
  fi
}

mkdir -p results/store

# The CI emulator's home screen is slow and keeps raising "Pixel Launcher isn't
# responding" pop-ups over everything. Hide system error pop-ups for the test.
adb shell settings put global hide_error_dialogs 1 || true
adb shell settings put global anr_show_background 0 || true
adb shell am force-stop com.google.android.apps.nexuslauncher || true

# Store screenshots: the test leaves cache/shot-request (with a name) in the
# app's own folder when a screen is ready; we photograph it and delete the note.
( while true; do
    n=$(adb shell run-as "$PKG" cat cache/shot-request 2>/dev/null | tr -cd 'A-Za-z0-9_-')
    if [ -n "$n" ]; then
      adb exec-out screencap -p > "results/store/$n.png" 2>/dev/null && echo "screenshot $n"
      adb shell run-as "$PKG" rm -f cache/shot-request > /dev/null 2>&1
    fi
    sleep 0.3
  done ) &
WATCH=$!

echo "== 1. Automated walkthrough (debug build, fake fingerprint) =="
flutter test integration_test/app_test.dart -d emulator-5554 > results/walkthrough.txt 2>&1 || status=1
kill $WATCH 2>/dev/null || true
grep -E "STEP:|tests? passed|failed|TestFailure|timed out" results/walkthrough.txt | head -40

echo "== 1b. Quick-seal walkthrough (memories open after 2 minutes) =="
adb uninstall "$PKG" > /dev/null 2>&1 || true
flutter test integration_test/quick_seal_test.dart -d emulator-5554 --dart-define=QUICK_SEAL=true \
  > results/quick-walkthrough.txt 2>&1 || status=1
grep -E "STEP:|tests? passed|failed|TestFailure|timed out|Expected|Actual" results/quick-walkthrough.txt | head -40
ls results/store

echo "== 2. The real APK, as a user would open it =="
adb uninstall "$PKG" > /dev/null 2>&1 || true
adb install -r apk/app-release.apk > results/install.txt 2>&1 || status=1
cat results/install.txt
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 1.2; shot 1-splash
sleep 5;   tap_text "Wait"; sleep 1; shot 2-onboarding
tap_text "Next"; sleep 1; shot 3-onboarding-2
tap_text "Skip"; sleep 2; shot 4-backup-choice
tap_text "This phone only"; sleep 1
tap_text "Continue without backup"; sleep 3; shot 5-lock-your-vault
# The emulator has no fingerprint, so this should explain how to add one.
sleep 3; shot 5-later

adb shell dumpsys appwidget | grep -i "OneLineWidget" | head -3 > results/widget.txt || true
echo "widget provider registered: $(test -s results/widget.txt && echo yes || echo NO)"
adb logcat -d > results/logcat.txt
grep -E "FATAL EXCEPTION|E/flutter|Unhandled Exception" -A15 results/logcat.txt > results/errors.txt || true
adb shell wm size > results/screen-size.txt || true

echo "== errors in the real APK =="; head -60 results/errors.txt || true
if grep -q "FATAL EXCEPTION" results/errors.txt; then
  echo "The real APK crashed."; status=1
fi
exit $status
