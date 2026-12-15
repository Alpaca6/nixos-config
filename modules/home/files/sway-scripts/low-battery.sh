#!/usr/bin/env bash
# Low-battery notification check
set -euo pipefail

BAT="/sys/class/power_supply/BAT0"
STATE_FILE="/tmp/low-battery-notified"

[ -r "$BAT/capacity" ] && [ -r "$BAT/status" ] || exit 0

CAP="$(< "$BAT/capacity")"
STATUS="$(< "$BAT/status")"

if [ "$STATUS" = "Discharging" ] && [ "$CAP" -le 15 ]; then
    if [ ! -f "$STATE_FILE" ]; then
        touch "$STATE_FILE"
        notify-send -u critical -a "Battery" \
            "Battery Low (${CAP}%)" \
            "Please connect AC power."
    fi
elif [ "$STATUS" != "Discharging" ] || [ "$CAP" -ge 18 ]; then
    rm -f "$STATE_FILE"
fi
