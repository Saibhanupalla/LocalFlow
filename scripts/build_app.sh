#!/bin/bash
# Builds LocalFlow.app into dist/.
#
# macOS grants privacy (TCC) permissions per code signature. Ad-hoc signing
# ("-") produces a new signature every build, which resets Microphone /
# Accessibility / Input Monitoring grants. If you have a signing identity
# (e.g. "Apple Development: you@example.com"), pass it to keep grants stable:
#
#   CODESIGN_IDENTITY="Apple Development" ./scripts/build_app.sh
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> swift build -c release"
swift build -c release

APP="dist/LocalFlow.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/LocalFlow "$APP/Contents/MacOS/LocalFlow"
cp Resources/Info.plist "$APP/Contents/Info.plist"

IDENTITY="${CODESIGN_IDENTITY:--}"
echo "==> codesign (identity: $IDENTITY)"
codesign --force --sign "$IDENTITY" "$APP"

echo "==> Built $APP"
echo "Run with: open $APP"
