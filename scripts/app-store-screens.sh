#!/bin/sh
# Regenerate the 6.9" App Store screenshots (1320x2868) into docs/app-store-screens/ from DEBUG fixtures (-BTFixtures).
# Uses its own simulator ("BetaTrace Screens 6.9", iPhone 17 Pro Max), created on first run; never touches other simulators.
#   sh scripts/app-store-screens.sh
set -eu
cd "$(dirname "$0")/.."

NAME="BetaTrace Screens 6.9"
BUNDLE=com.davidcilliers.betatrace
OUT="${OUT:-docs/app-store-screens}"
APPEARANCE="${APPEARANCE:-light}"   # light|dark (the website uses both)
DD="${DERIVED_DATA:-build/screens-dd}"
WAIT="${WAIT:-4}"

UDID=$(xcrun simctl list devices available | grep -F "$NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
if [ -z "$UDID" ]; then
  RUNTIME=$(xcrun simctl list runtimes available | grep -o 'com.apple.CoreSimulator.SimRuntime.iOS-2[6-9][-0-9]*' | tail -1)
  UDID=$(xcrun simctl create "$NAME" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max "$RUNTIME")
fi
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl ui "$UDID" appearance "$APPEARANCE"
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100

echo "Building Debug (fixtures are DEBUG-only)..."
xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Debug \
  -destination "id=$UDID" -derivedDataPath "$DD" -quiet build
xcrun simctl install "$UDID" "$DD/Build/Products/Debug-iphonesimulator/App.app"
mkdir -p "$OUT"

# shot <file> <BTTab: home|log|glucose|coach|meals> (DEBUG launch arg handled in BetaTraceApp.swift)
shot() {
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE" -BTFixtures -BTTab "$2" >/dev/null
  sleep "$WAIT"
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$1" >/dev/null 2>&1
  echo "  $OUT/$1"
}

shot 1-home.png home
shot 2-log-meal.png log
shot 3-glucose.png glucose
shot 4-coach.png coach
shot 5-meals.png meals

xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
xcrun simctl status_bar "$UDID" clear
echo "Done. Upload these under App Store Connect > iPhone 6.9\" Display."
