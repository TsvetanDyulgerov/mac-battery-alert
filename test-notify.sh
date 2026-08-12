#!/bin/bash
# Fires one real ntfy push immediately, independent of actual battery level.
# Use this first to confirm your phone is subscribed correctly.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ ! -f "$DIR/config.sh" ]; then
  echo "Missing config.sh — copy config.example.sh to config.sh and set your ntfy topic first."
  exit 1
fi
# shellcheck disable=SC1091
source "$DIR/config.sh"

curl -s \
  -H "Title: Battery guardian test" \
  -H "Priority: default" \
  -H "Tags: white_check_mark" \
  -d "If you see this on your phone, the notify path works." \
  "$NTFY_SERVER/$NTFY_TOPIC"

echo
echo "Sent to topic: $NTFY_TOPIC"
