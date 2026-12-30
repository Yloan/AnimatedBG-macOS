#!/bin/bash
# Builds build/AnimatedBG.app (release, signed ad hoc for local use).
# SwiftPM's own build folder is kept in ~/Library/Caches; override it with SCRATCH_PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
SCRATCH="${SCRATCH_PATH:-$HOME/Library/Caches/AnimatedBG-build}"
APP="build/AnimatedBG.app"

swift build -c release --product AnimatedBG --scratch-path "$SCRATCH"
BIN="$(swift build -c release --product AnimatedBG --scratch-path "$SCRATCH" --show-bin-path)/AnimatedBG"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AnimatedBG"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.yloan.AnimatedBG</string>
  <key>CFBundleName</key><string>AnimatedBG</string>
  <key>CFBundleExecutable</key><string>AnimatedBG</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleDevelopmentRegion</key><string>fr</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# Extended attributes (iCloud, Finder) make codesign fail.
xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "OK: $APP"
