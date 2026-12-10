#!/bin/bash
# Build ScrollFlip.app and install it as a per-user LaunchAgent.
set -euo pipefail

LABEL="local.scrollflip"   # also the app's bundle ID, which Accessibility permission is tied to
APP="$HOME/Applications/ScrollFlip.app"
BIN="$APP/Contents/MacOS/scrollflip"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/scrollflip.log"
DOMAIN="gui/$(id -u)"
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"

cdhash() { codesign -dvvv "$APP" 2>&1 | awk -F= '/^CDHash=/{print $2}' || true; }

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "swiftc not found. Install the Xcode Command Line Tools first:"
  echo "  xcode-select --install"
  exit 1
fi

echo "==> Building ScrollFlip.app"
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
OLD_HASH=$(cdhash)
mkdir -p "$APP/Contents/MacOS" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cd "$SRC_DIR"
swiftc -O scrollflip.swift -o "$BIN"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.scrollflip</string>
  <key>CFBundleName</key><string>ScrollFlip</string>
  <key>CFBundleExecutable</key><string>scrollflip</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
codesign --force --sign - --identifier "$LABEL" "$APP" 2>/dev/null

# macOS ties the Accessibility grant to the app's exact signature. If the build changed,
# the old grant is dead weight: clear it so System Settings doesn't show a stale,
# switched-on duplicate that does nothing. Unchanged builds keep their permission.
if [ "$OLD_HASH" != "$(cdhash)" ]; then
  tccutil reset Accessibility "$LABEL" >/dev/null 2>&1 || true
fi

echo "==> Installing LaunchAgent ($PLIST)"
rm -f "$LOG"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$BIN</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>StandardErrorPath</key>
	<string>$LOG</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"

sleep 2
if ! launchctl print "$DOMAIN/$LABEL" 2>/dev/null | grep -q "state = running"; then
  echo "!! ScrollFlip did not start. Check $LOG"
  exit 1
fi

if grep -q "scrollflip: running" "$LOG" 2>/dev/null; then
  echo "==> ScrollFlip is running."
else
  echo "==> ScrollFlip is waiting for Accessibility permission."
  echo "    Turn on 'ScrollFlip' in System Settings > Privacy & Security > Accessibility."
  echo "    It starts working within 2 seconds, no restart needed."
  open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
fi

if [ "$(defaults read -g com.apple.swipescrolldirection 2>/dev/null || echo 1)" = "0" ]; then
  echo
  echo "Tip: Natural scrolling is OFF, so your trackpad scrolls the traditional way."
  echo "Turn on System Settings > Trackpad > Scroll & Zoom > 'Natural scrolling'."
  echo "ScrollFlip then flips only the mouse back."
fi
