#!/bin/bash
# Installs the LaunchDaemon as root so it can call `pmset schedule wake`
# without a password prompt on every run. Must be run with sudo.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLIST_NAME="local.macbatteryalert.plist"
PLIST_SRC="$DIR/launchd/$PLIST_NAME"
PLIST_DST="/Library/LaunchDaemons/$PLIST_NAME"

if [ "$EUID" -ne 0 ]; then
  echo "This installs a system LaunchDaemon — run it with sudo:"
  echo "  sudo ./install.sh"
  exit 1
fi

if [ ! -f "$DIR/config.sh" ]; then
  echo "Missing config.sh — copy config.example.sh to config.sh and set your ntfy topic first."
  exit 1
fi

chmod +x "$DIR/bin/battery-guardian.sh"
mkdir -p "$DIR/state"

sed "s|__PROJECT_DIR__|$DIR|g" "$PLIST_SRC" > "$PLIST_DST"
chown root:wheel "$PLIST_DST"
chmod 644 "$PLIST_DST"

launchctl bootout system "$PLIST_DST" 2>/dev/null || true
launchctl bootstrap system "$PLIST_DST"
launchctl enable "system/local.macbatteryalert"
launchctl kickstart -k "system/local.macbatteryalert"

echo "Installed and started."
echo "Status:  sudo launchctl print system/local.macbatteryalert | head -20"
echo "Logs:    tail -f '$DIR/state/guardian.log'"
echo "Pending scheduled wake: pmset -g sched"
