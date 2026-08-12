# mac-battery-alert

Pushes a notification to your phone before your Mac's battery dies —
even while the lid is closed and it's asleep.

## How it works

A root LaunchDaemon uses `pmset schedule wake` to briefly, silently wake
the Mac at an interval that shortens as the battery drops. Each wake it
checks battery %, pushes an alert via [ntfy](https://ntfy.sh) if unplugged
and low, then schedules the next wake and lets macOS re-sleep on its own.

| Battery | Recheck every | Alert |
|---|---|---|
| > 20% | 20 min | — |
| 10–20% | 10 min | once, then every 15 min if still there |
| 5–10% | 5 min | "plug in soon" |
| ≤ 5% | 5 min | urgent — shutdown imminent |

Plugging in resets everything and cancels the wake schedule.

## Setup

```bash
cp config.example.sh config.sh
```

Edit `config.sh` and set `NTFY_TOPIC` to something private and hard to
guess (e.g. `openssl rand -hex 8`). `ntfy.sh` is a public, unauthenticated
broker — anyone with that exact string can read or send to it, so treat
it like a password and never commit or share it. `config.sh` is
gitignored for this reason.

Install the [ntfy app](https://apps.apple.com/app/ntfy/id1625396347) on
your phone and subscribe to your topic, then:

```bash
./test-notify.sh      # confirm the push arrives
sudo ./install.sh     # activate the LaunchDaemon (needs sudo)
```

It now runs permanently in the background, starting on every boot, with
no login or app required.

## Useful commands

```bash
sudo launchctl print system/local.macbatteryalert | head -20   # loaded?
pmset -g sched                                                  # next scheduled wake
tail -f state/guardian.log                                      # run history
./bin/battery-guardian.sh --simulate-pct 8                      # dry-run the alert logic
sudo ./uninstall.sh                                              # remove it
```

## Limitations

- A wake with no network yet (e.g. reconnecting Wi-Fi) waits up to ~12s
  before giving up on that one alert; it retries next wake.
- Checks on a fixed schedule per tier, not actual discharge rate — lower
  `CHECK_INTERVAL_CRITICAL` in `config.sh` for faster reaction near empty.
