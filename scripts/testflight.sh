#!/bin/sh
# Archive BetaTrace (Release) and upload it to App Store Connect / TestFlight.
# Needs a paid Apple Developer account and an App Store Connect API key (docs/app-store.md):
#   TEAM_ID=XXXXXXXXXX ASC_KEY_ID=... ASC_ISSUER_ID=... ASC_KEY_PATH=~/keys/AuthKey_XXXX.p8 sh scripts/testflight.sh
# Build number defaults to a UTC timestamp (always increasing, same for app + widget); override with BUILD_NUMBER=42.
# The version (1.0) is MARKETING_VERSION in the project; bump it there for a new App Store version.
set -eu
cd "$(dirname "$0")/.."

missing=""
[ -n "${TEAM_ID:-}" ] || missing="$missing TEAM_ID"
[ -n "${ASC_KEY_ID:-}" ] || missing="$missing ASC_KEY_ID"
[ -n "${ASC_ISSUER_ID:-}" ] || missing="$missing ASC_ISSUER_ID"
[ -n "${ASC_KEY_PATH:-}" ] || missing="$missing ASC_KEY_PATH"
if [ -n "$missing" ]; then
  echo "error: missing env:$missing" >&2
  echo "  TEAM_ID       10-char team id (developer.apple.com > Account > Membership)" >&2
  echo "  ASC_KEY_ID    App Store Connect > Users and Access > Integrations > App Store Connect API" >&2
  echo "  ASC_ISSUER_ID same page, above the key list" >&2
  echo "  ASC_KEY_PATH  path to the downloaded AuthKey_<id>.p8 (keep it out of the repo)" >&2
  exit 1
fi
[ -f "$ASC_KEY_PATH" ] || { echo "error: ASC_KEY_PATH not found: $ASC_KEY_PATH" >&2; exit 1; }

BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
OUT="${OUT_DIR:-build/testflight}"
ARCHIVE="$OUT/BetaTrace-$BUILD_NUMBER.xcarchive"
OPTIONS="$OUT/ExportOptions.plist"
mkdir -p "$OUT"
sed "s/TEAM_ID_PLACEHOLDER/$TEAM_ID/" ios/ExportOptions-AppStore.plist > "$OPTIONS"

echo "Archiving BetaTrace build $BUILD_NUMBER..."
xcodebuild archive -project ios/App/App.xcodeproj -scheme App -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$TEAM_ID" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  -allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"

echo "Uploading to App Store Connect..."
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OPTIONS" -exportPath "$OUT/export" \
  -allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"

echo "Uploaded build $BUILD_NUMBER. It shows in App Store Connect > TestFlight once processed (usually 10-30 min)."
