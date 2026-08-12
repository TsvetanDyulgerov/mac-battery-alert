#!/bin/bash
# Stops and removes both LaunchDaemons (and any legacy pre-rename one),
# and cancels exactly the wake events they scheduled — nothing else.
set -euo pipefail

DEPLOY_DIR="/Library/Application Support/mac-battery-alert"
LAUNCHD_DIR="/Library/LaunchDaemons"

if [ "$EUID" -ne 0 ]; then
  echo "Run this with sudo:"
  echo "  sudo ./uninstall.sh"
  exit 1
fi

# Cancel only the specific wake times we scheduled, before removing the
# state files that record them — leaves unrelated system-scheduled wakes
# (Mail fetch, backups, etc.) untouched.
for f in "$DEPLOY_DIR/state/state.env" "$DEPLOY_DIR/state/watchdog-state.env"; do
  if [ -f "$f" ]; then
    LAST_SCHEDULED=""
    # shellcheck disable=SC1090
    source "$f"
    if [ -n "$LAST_SCHEDULED" ]; then
      pmset schedule cancel wake "$LAST_SCHEDULED" 2>/dev/null || true
    fi
  fi
done

for label in local.macbatteryalert local.macbatteryalert.watchdog local.batteryguardian; do
  launchctl bootout "system/$label" 2>/dev/null || true
  rm -f "$LAUNCHD_DIR/$label.plist"
done

echo "Uninstalled (guardian, watchdog, and any legacy daemon)."
echo "Deployed files at '$DEPLOY_DIR' were left in place — remove manually if you want:"
echo "  sudo rm -rf '$DEPLOY_DIR'"
