#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/NovaGameBooster.xcodeproj"
SCHEME="NovaGameBooster"
BUILD="$ROOT/build"
ARCHIVE="$BUILD/NovaGameBooster.xcarchive"
APP="$ARCHIVE/Products/Applications/NovaGameBooster.app"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "ERROR: xcodebuild is required. Run this script on macOS with Xcode installed." >&2
  exit 1
fi
mkdir -p "$BUILD"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" archive
if [ ! -d "$APP" ]; then
  echo "ERROR: Archived .app not found at $APP" >&2
  exit 1
fi
PAYLOAD="$BUILD/Payload"
rm -rf "$PAYLOAD"
mkdir -p "$PAYLOAD"
cp -R "$APP" "$PAYLOAD/"
(
  cd "$BUILD"
  rm -f NovaGameBooster-unsigned.ipa
  /usr/bin/zip -qr NovaGameBooster-unsigned.ipa Payload
)
rm -rf "$PAYLOAD"
echo "Created: $BUILD/NovaGameBooster-unsigned.ipa"
echo "This IPA is unsigned and must be signed before installation."
