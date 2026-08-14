#!/bin/bash
# Runs on every launchd trigger (boot, every StartInterval tick, and every
# scheduled `pmset wake`). Checks battery state, pushes an ntfy alert if
# low, then re-arms the next hardware wake so it keeps running even
# through a closed-lid sleep.

set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="$DIR/state"
STATE_FILE="$STATE_DIR/state.env"
LOG_FILE="$STATE_DIR/guardian.log"
mkdir -p "$STATE_DIR"
touch "$STATE_FILE" "$LOG_FILE"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG_FILE"; }

if [ -f "$DIR/config.sh" ]; then
  # shellcheck disable=SC1091
  source "$DIR/config.sh"
else
  log "ERROR: config.sh missing (copy config.example.sh to config.sh first)"
  exit 1
fi

# --- read battery state (or accept a simulated one for testing) ---
SIM_PCT=""
if [ "${1:-}" = "--simulate-pct" ] && [ -n "${2:-}" ]; then
  SIM_PCT="$2"
fi

if [ -n "$SIM_PCT" ]; then
  PCT="$SIM_PCT"
  ON_AC=0
  log "SIMULATED run: pct=$PCT on_ac=0"
else
  BATT_OUT="$(pmset -g batt)"
  PCT="$(echo "$BATT_OUT" | grep -o '[0-9]\{1,3\}%' | head -1 | tr -d '%')"
  if echo "$BATT_OUT" | head -1 | grep -q "AC Power"; then
    ON_AC=1
  else
    ON_AC=0
  fi
fi

if [ -z "$PCT" ]; then
  log "ERROR: could not parse battery percentage from pmset output"
  exit 1
fi

NOW=$(date +%s)

# --- load previous state ---
PREV_PCT=""
PREV_TS=""
LAST_TIER="none"
LAST_NOTIFY_TS=0
LAST_SCHEDULED=""
if [ -s "$STATE_FILE" ]; then
  # shellcheck disable=SC1090
  source "$STATE_FILE"
fi

write_state() {
  cat >"$STATE_FILE" <<EOF
PREV_PCT=$PCT
PREV_TS=$NOW
LAST_TIER=$1
LAST_NOTIFY_TS=$2
LAST_SCHEDULED=$3
EOF
}

# --- on AC power: nothing to guard against, reset and stop ---
if [ "$ON_AC" = "1" ]; then
  log "On AC at ${PCT}%. Resetting state."
  if [ -n "$LAST_SCHEDULED" ] && [ "$EUID" -eq 0 ]; then
    pmset schedule cancel wake "$LAST_SCHEDULED" >>"$LOG_FILE" 2>&1 || true
    log "Cancelled pending wake at $LAST_SCHEDULED (now on AC)"
  fi
  write_state "none" 0 ""
  exit 0
fi

# --- on battery: classify tier ---
if [ "$PCT" -le "$EMERGENCY_PCT" ]; then
  TIER=emergency; INTERVAL=$CHECK_INTERVAL_CRITICAL
elif [ "$PCT" -le "$CRITICAL_PCT" ]; then
  TIER=critical; INTERVAL=$CHECK_INTERVAL_CRITICAL
elif [ "$PCT" -le "$WARN_PCT" ]; then
  TIER=warn; INTERVAL=$CHECK_INTERVAL_WARN
else
  TIER=normal; INTERVAL=$CHECK_INTERVAL_NORMAL
fi
log "On battery at ${PCT}%. tier=$TIER prev_tier=$LAST_TIER"

# --- decide whether to notify: new (worse) tier, or repeat nag ---
SHOULD_NOTIFY=0
if [ "$TIER" != "normal" ]; then
  if [ "$TIER" != "$LAST_TIER" ]; then
    SHOULD_NOTIFY=1
  elif [ $((NOW - LAST_NOTIFY_TS)) -ge "$REPEAT_ALERT_SECS" ]; then
    SHOULD_NOTIFY=1
  fi
fi

NEW_NOTIFY_TS=$LAST_NOTIFY_TS
if [ "$SHOULD_NOTIFY" = "1" ]; then
  # brief-wake network may still be reconnecting; give it a few seconds
  NET_OK=0
  for _ in 1 2 3 4 5 6; do
    if curl -s -m 3 -o /dev/null "$NTFY_SERVER"; then
      NET_OK=1
      break
    fi
    sleep 2
  done

  if [ "$NET_OK" = "1" ]; then
    PRIORITY="default"
    MSG="Mac is at ${PCT}% and unplugged."
    case "$TIER" in
      warn) PRIORITY="high"; MSG="$MSG This is your ${WARN_PCT}% warning." ;;
      critical) PRIORITY="high"; MSG="$MSG Plug it in soon." ;;
      emergency) PRIORITY="urgent"; MSG="$MSG It may shut down very soon!" ;;
    esac

    curl -s \
      -H "Title: Mac battery: ${PCT}%" \
      -H "Priority: $PRIORITY" \
      -H "Tags: warning,battery" \
      -d "$MSG" \
      "$NTFY_SERVER/$NTFY_TOPIC" >>"$LOG_FILE" 2>&1
    NEW_NOTIFY_TS=$NOW
    log "Notified (tier=$TIER, pct=${PCT}%, priority=$PRIORITY)"
  else
    log "WARN: no network after wake, skipped notification for tier=$TIER"
  fi
fi

# --- re-arm the next hardware wake, cancelling only our own previous entry ---
NEXT_WAKE_STR="$LAST_SCHEDULED"
if [ -z "$SIM_PCT" ] && [ "$EUID" -eq 0 ]; then
  if [ -n "$LAST_SCHEDULED" ]; then
    pmset schedule cancel wake "$LAST_SCHEDULED" >>"$LOG_FILE" 2>&1 || true
  fi
  NEXT_WAKE_TS=$((NOW + INTERVAL))
  NEXT_WAKE_STR="$(date -r "$NEXT_WAKE_TS" '+%m/%d/%y %H:%M:%S')"
  pmset schedule wake "$NEXT_WAKE_STR" >>"$LOG_FILE" 2>&1
  log "Scheduled next wake at $NEXT_WAKE_STR (in ${INTERVAL}s)"
elif [ -z "$SIM_PCT" ]; then
  log "Not root, skipped pmset schedule"
fi

write_state "$TIER" "$NEW_NOTIFY_TS" "$NEXT_WAKE_STR"
