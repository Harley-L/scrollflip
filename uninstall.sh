#!/bin/bash
# Stop ScrollFlip and remove everything install.sh created.
set -uo pipefail

LABEL="local.scrollflip"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
tccutil reset Accessibility "$LABEL" >/dev/null 2>&1 || true
rm -rf "$HOME/Applications/ScrollFlip.app"
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" \
      "$HOME/Library/Logs/scrollflip.log"
echo "ScrollFlip removed."
