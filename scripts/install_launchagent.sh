#!/usr/bin/env bash
# Installs a user LaunchAgent that reapplies the VG258QM EDID whenever the
# monitor is connected with an unreadable EDID (for example after a reboot or
# after unplugging and reconnecting the USB-C to HDMI adapter).
set -euo pipefail

LABEL="com.raulmoracode.vg258qm-edid"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
BIN="$ROOT/bin/force_edid"
EDID="$ROOT/edid/vg258qm_edid.bin"
LOG="$HOME/Library/Logs/$LABEL.log"
DOMAIN="gui/$(id -u)"

if [[ ! -x "$BIN" ]]; then
  echo "Building force_edid..."
  make -C "$ROOT" build
fi

if [[ ! -f "$EDID" ]]; then
  echo "Missing EDID file: $EDID" >&2
  exit 1
fi

mkdir -p "$HOME/Library/LaunchAgents" "$(dirname "$LOG")"

xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

BIN_XML="$(xml_escape "$BIN")"
EDID_XML="$(xml_escape "$EDID")"
LOG_XML="$(xml_escape "$LOG")"

cat > "$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/sh</string>
        <string>-c</string>
        <string>exec "$BIN_XML" "$EDID_XML" &gt;/dev/null 2&gt;&gt;"$LOG_XML"</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>StartInterval</key>
    <integer>10</integer>
    <key>ProcessType</key>
    <string>Background</string>
</dict>
</plist>
PLIST_EOF

plutil -lint "$PLIST" >/dev/null

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
launchctl bootstrap "$DOMAIN" "$PLIST"
launchctl enable "$DOMAIN/$LABEL" 2>/dev/null || true

echo "Installed and loaded $LABEL"
echo "Plist: $PLIST"
echo "The EDID is reapplied every 10 seconds while the monitor is connected."
