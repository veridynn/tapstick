#!/bin/bash
# Builds build/Tapstick.app (ad-hoc signed) with the Command Line Tools; no Xcode needed.
# Extra arguments go to `swift build` (Homebrew passes --disable-sandbox).
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release "$@"
APP=build/Tapstick.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Tapstick "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi
codesign --force --sign - --identifier com.veridynn.tapstick "$APP"
echo "$APP"
