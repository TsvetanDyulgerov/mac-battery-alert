#!/bin/bash
# Stops and removes the LaunchDaemon, and clears any pending scheduled wake.
set -euo pipefail

PLIST_DST="/Library/LaunchDaemons/local.macbatteryalert.plist"

if [ "$EUID" -ne 0 ]; then
  echo "Run this with sudo:"
  echo "  sudo ./uninstall.sh"
  exit 1
fi

launchctl bootout system "$PLIST_DST" 2>/dev/null || true
rm -f "$PLIST_DST"
pmset schedule cancelall 2>/dev/null || true

echo "Uninstalled. Any scheduled wake was cancelled."
echo "(Project files, config.sh, and logs under state/ were left in place.)"
