#!/bin/bash
# Independent liveness check for battery-guardian.sh. Runs on its own
# separately-scheduled wake chain so it keeps working even if the main
# guardian breaks entirely (stale path, crash, disabled, etc.) and goes
# silent. Alerts via the same ntfy topic if the guardian hasn't checked
# in for longer than expected.

set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="$DIR/state"
GUARDIAN_STATE="$STATE_DIR/state.env"
LOG_FILE="$STATE_DIR/watchdog.log"
STATE_FILE="$STATE_DIR/watchdog-state.env"
mkdir -p "$STATE_DIR"
touch "$LOG_FILE" "$STATE_FILE"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG_FILE"; }

if [ -f "$DIR/config.sh" ]; then
  # shellcheck disable=SC1091
  source "$DIR/config.sh"
else
  log "ERROR: config.sh missing"
  exit 1
fi

WATCHDOG_STALE_BATTERY_MIN="${WATCHDOG_STALE_BATTERY_MIN:-25}"
WATCHDOG_STALE_AC_MIN="${WATCHDOG_STALE_AC_MIN:-180}"
WATCHDOG_INTERVAL_BATTERY="${WATCHDOG_INTERVAL_BATTERY:-600}"
WATCHDOG_INTERVAL_AC="${WATCHDOG_INTERVAL_AC:-3600}"

BATT_OUT="$(pmset -g batt)"
if echo "$BATT_OUT" | head -1 | grep -q "AC Power"; then
  ON_AC=1
else
  ON_AC=0
fi

NOW=$(date +%s)

LAST_ALERT_TS=0
LAST_SCHEDULED=""
if [ -s "$STATE_FILE" ]; then
  # shellcheck disable=SC1090
  source "$STATE_FILE"
fi

if [ "$ON_AC" = "1" ]; then
  STALE_LIMIT=$((WATCHDOG_STALE_AC_MIN * 60))
  INTERVAL=$WATCHDOG_INTERVAL_AC
else
  STALE_LIMIT=$((WATCHDOG_STALE_BATTERY_MIN * 60))
  INTERVAL=$WATCHDOG_INTERVAL_BATTERY
fi

NEW_ALERT_TS=$LAST_ALERT_TS
if [ ! -f "$GUARDIAN_STATE" ]; then
  # Guardian hasn't produced its first state file yet (e.g. fresh install
  # racing the guardian's own first run) — nothing to compare against yet.
  log "on_ac=$ON_AC guardian state file not present yet, skipping check"
else
  GUARDIAN_MTIME=$(stat -f %m "$GUARDIAN_STATE" 2>/dev/null || echo "$NOW")
  STALE_SECS=$((NOW - GUARDIAN_MTIME))
  log "on_ac=$ON_AC guardian_stale_secs=$STALE_SECS limit=$STALE_LIMIT"

  if [ "$STALE_SECS" -ge "$STALE_LIMIT" ]; then
    # Re-notify at most every 30 min while it stays broken, don't spam every tick.
    if [ $((NOW - LAST_ALERT_TS)) -ge 1800 ]; then
      for _ in 1 2 3 4 5 6; do
        curl -s -m 3 -o /dev/null "$NTFY_SERVER" && break
        sleep 2
      done
      curl -s \
        -H "Title: Battery guardian is not checking in" \
        -H "Priority: high" \
        -H "Tags: warning,eye" \
        -d "No update from the main battery check in over ${STALE_SECS}s. It may be broken — battery is NOT being actively monitored right now." \
        "$NTFY_SERVER/$NTFY_TOPIC" >>"$LOG_FILE" 2>&1
      NEW_ALERT_TS=$NOW
      log "ALERTED: guardian stale for ${STALE_SECS}s"
    fi
  fi
fi

# --- re-arm our own next wake, cancelling only our own previous entry ---
NEXT_WAKE_STR="$LAST_SCHEDULED"
if [ "$EUID" -eq 0 ]; then
  if [ -n "$LAST_SCHEDULED" ]; then
    pmset schedule cancel wake "$LAST_SCHEDULED" >>"$LOG_FILE" 2>&1 || true
  fi
  NEXT_WAKE_TS=$((NOW + INTERVAL))
  NEXT_WAKE_STR="$(date -r "$NEXT_WAKE_TS" '+%m/%d/%y %H:%M:%S')"
  pmset schedule wake "$NEXT_WAKE_STR" >>"$LOG_FILE" 2>&1
  log "Scheduled next watchdog wake at $NEXT_WAKE_STR (in ${INTERVAL}s)"
else
  log "Not root, skipped pmset schedule"
fi

cat >"$STATE_FILE" <<EOF
LAST_ALERT_TS=$NEW_ALERT_TS
LAST_SCHEDULED=$NEXT_WAKE_STR
EOF
