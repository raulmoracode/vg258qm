#!/usr/bin/env bash
# Stops and removes the user LaunchAgent installed by install_launchagent.sh.
set -euo pipefail

LABEL="com.raulmoracode.vg258qm-edid"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
rm -f "$PLIST"
echo "Uninstalled $LABEL"
