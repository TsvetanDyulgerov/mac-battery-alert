#!/bin/bash
# Copy this file to config.sh and fill in your own values.
# config.sh is gitignored since the ntfy topic below acts like a shared secret
# (anyone who knows it can read your alerts or send fake ones).

# Get the ntfy app from the App Store, then subscribe to this exact topic.
# Pick your own random string, or generate one with: openssl rand -hex 6
NTFY_TOPIC="mac-battery-CHANGE-ME"
NTFY_SERVER="https://ntfy.sh"

# Percent-of-battery thresholds (unplugged only; ignored while charging)
WARN_PCT=20        # first heads-up
CRITICAL_PCT=10    # plug in soon
EMERGENCY_PCT=5    # plug in NOW, shutdown imminent

# How often to wake the Mac and re-check, per tier (seconds)
CHECK_INTERVAL_NORMAL=1200    # 20 min — above WARN_PCT
CHECK_INTERVAL_WARN=600       # 10 min — WARN_PCT..CRITICAL_PCT
CHECK_INTERVAL_CRITICAL=300   # 5 min  — at/below CRITICAL_PCT

# Re-send a notification this often while stuck in a bad tier, so one
# missed push doesn't mean you never find out (seconds)
REPEAT_ALERT_SECS=900
