#!/usr/bin/env bash
#
# Builds BatteryStats and assembles a minimal .app bundle.
#
# Usage:  ./make_app.sh
# Then:   open BatteryStats.app
#
set -euo pipefail
cd "$(dirname "$0")"

echo "==> Building (release)…"
swift build -c release

APP="BatteryStats.app"
BIN=".build/release/BatteryStats"

if [ ! -f "$BIN" ]; then
    echo "error: build product not found at $BIN" >&2
    exit 1
fi

echo "==> Assembling ${APP}..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BatteryStats"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Optional icon: drop an AppIcon.icns into Resources/ and it will be picked up.
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true
fi

echo "==> Ad-hoc signing (so Gatekeeper is happy for local use)…"
codesign --force --sign - "$APP" 2>/dev/null || echo "    (codesign skipped — not critical for local runs)"

echo
echo "Done. Launch with:  open $APP"
echo "Or run directly:    swift run -c release"
