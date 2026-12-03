#!/bin/bash
# Build a real TagOut.app from the SPM target (ad-hoc signed).
# Fixes, vs the raw binary: notifications, keyboard input, SettingsLink,
# proper bundle identity com.zhephree.tagout. No paid Developer ID needed.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=TagOut.app
rm -rf "$APP"
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build -c release 2>&1 | tail -2

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/TagOut "$APP/Contents/MacOS/TagOut"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.zhephree.tagout</string>
  <key>CFBundleName</key><string>TagOut</string>
  <key>CFBundleExecutable</key><string>TagOut</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSUserNotificationsUsageDescription</key><string>TagOut notifies when a handed-off session finishes or needs you.</string>
</dict>
</plist>
PLIST
# Ad-hoc sign (no Developer ID required). Gatekeeper will ask once on
# first launch from Finder; `xattr -d com.apple.quarantine` skips that.
codesign --force --deep --sign - "$APP"
echo "built: $APP"
open "$APP" 2>/dev/null || "./$APP/Contents/MacOS/TagOut" &
echo "launched"
