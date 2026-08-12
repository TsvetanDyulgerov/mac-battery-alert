#!/bin/bash
# Deploys battery-guardian.sh + watchdog.sh to a stable system location,
# independent of wherever this project folder happens to live, and
# installs both as root LaunchDaemons. Must be run with sudo.
#
# Deploying a copy (rather than pointing the daemon at this project folder
# directly) means renaming/moving this folder later can't silently break
# the running daemon the way it did before — see README.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="/Library/Application Support/mac-battery-alert"
LAUNCHD_DIR="/Library/LaunchDaemons"

GUARDIAN_LABEL="local.macbatteryalert"
WATCHDOG_LABEL="local.macbatteryalert.watchdog"
LEGACY_LABEL="local.batteryguardian"   # pre-rename name; cleaned up if present

if [ "$EUID" -ne 0 ]; then
  echo "This installs system LaunchDaemons — run it with sudo:"
  echo "  sudo ./install.sh"
  exit 1
fi

if [ ! -f "$DIR/config.sh" ]; then
  echo "Missing config.sh — copy config.example.sh to config.sh and set your ntfy topic first."
  exit 1
fi

# Always clean up any previous install first, including the legacy
# pre-rename daemon — makes this script safe to re-run any time, and means
# a stale orphaned copy can never keep running silently against a dead path.
for label in "$GUARDIAN_LABEL" "$WATCHDOG_LABEL" "$LEGACY_LABEL"; do
  launchctl bootout "system/$label" 2>/dev/null || true
  rm -f "$LAUNCHD_DIR/$label.plist"
done

mkdir -p "$DEPLOY_DIR/bin" "$DEPLOY_DIR/state"
cp "$DIR/bin/battery-guardian.sh" "$DEPLOY_DIR/bin/battery-guardian.sh"
cp "$DIR/bin/watchdog.sh" "$DEPLOY_DIR/bin/watchdog.sh"
cp "$DIR/config.sh" "$DEPLOY_DIR/config.sh"
chmod +x "$DEPLOY_DIR/bin/battery-guardian.sh" "$DEPLOY_DIR/bin/watchdog.sh"
chmod 600 "$DEPLOY_DIR/config.sh"
chown -R root:wheel "$DEPLOY_DIR"

for name in local.macbatteryalert.plist local.macbatteryalert.watchdog.plist; do
  sed "s|__PROJECT_DIR__|$DEPLOY_DIR|g" "$DIR/launchd/$name" > "$LAUNCHD_DIR/$name"
  chown root:wheel "$LAUNCHD_DIR/$name"
  chmod 644 "$LAUNCHD_DIR/$name"
done

launchctl bootstrap system "$LAUNCHD_DIR/local.macbatteryalert.plist"
launchctl enable "system/$GUARDIAN_LABEL"
launchctl kickstart -k "system/$GUARDIAN_LABEL"

launchctl bootstrap system "$LAUNCHD_DIR/local.macbatteryalert.watchdog.plist"
launchctl enable "system/$WATCHDOG_LABEL"
launchctl kickstart -k "system/$WATCHDOG_LABEL"

echo "Installed and started (guardian + watchdog)."
echo "Deployed to: $DEPLOY_DIR"
echo
echo "Status:  sudo launchctl print system/$GUARDIAN_LABEL | head -15"
echo "         sudo launchctl print system/$WATCHDOG_LABEL | head -15"
echo "Logs:    tail -f '$DEPLOY_DIR/state/guardian.log' '$DEPLOY_DIR/state/watchdog.log'"
echo "Pending scheduled wakes: pmset -g sched"
echo
echo "Note: this deploys a COPY of the scripts and config. If you edit"
echo "config.sh or the scripts afterward, re-run 'sudo ./install.sh' to redeploy."
