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
cp -R runner "$APP/Contents/Resources/runner"
chmod +x "$APP/Contents/Resources/runner/"*.sh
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
# Install + relaunch the single running instance. The LaunchAgent owns
# /Applications/TagOut.app; a second copy (repo build) would double-handle
# sleep/wake, and the app refuses to start alongside another instance.
# Copy the new bundle BEFORE restarting so launchd's respawn finds the new
# binary, and let kickstart do the only kill (pkill + kickstart races and
# makes launchd fail a spawn with OS_REASON_CODESIGNING).
rm -rf /Applications/TagOut.app
cp -r "$APP" /Applications/
# Refresh LaunchServices' cached signature for the replaced bundle; without
# this launchd's first spawn fails with OS_REASON_CODESIGNING and retries 10s later.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/TagOut.app 2>/dev/null || true
if launchctl print "gui/$(id -u)/com.zhephree.tagout" >/dev/null 2>&1; then
  # bootout + bootstrap re-reads the replaced bundle; kickstart -k hits
  # launchd's stale signature cache (OS_REASON_CODESIGNING) and retries 10s later.
  launchctl bootout "gui/$(id -u)/com.zhephree.tagout" 2>/dev/null || true
  sleep 0.3
  launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.zhephree.tagout.plist" 2>/dev/null \
    || launchctl kickstart "gui/$(id -u)/com.zhephree.tagout"
  pkill -f "/Users/.*/TagOut.app/Contents/MacOS/TagOut" 2>/dev/null || true
else
  pkill -x TagOut 2>/dev/null || true
  open /Applications/TagOut.app 2>/dev/null || true
fi
echo "installed + relaunched: /Applications/TagOut.app"
