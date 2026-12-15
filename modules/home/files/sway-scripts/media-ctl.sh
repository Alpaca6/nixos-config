#!/usr/bin/env bash
# Media control (Soloist when active, otherwise playerctl)
set -euo pipefail

ACTION="${1:-play-pause}"

refresh_waybar() {
    pkill -RTMIN+9 -x .waybar-wrapped 2>/dev/null || pkill -RTMIN+9 -x waybar 2>/dev/null || true
}

if systemctl --user is-active --quiet soloist.service; then
    STATUS="$(soloist ctl now --json 2>/dev/null | jq -r '.status // empty' || true)"
    if [ "$STATUS" = "playing" ] || [ "$STATUS" = "paused" ]; then
        case "$ACTION" in
            play-pause)
                if [ "$STATUS" = "playing" ]; then
                    soloist ctl pause >/dev/null 2>&1 || true
                else
                    soloist ctl play >/dev/null 2>&1 || true
                fi
                ;;
            next)     soloist ctl next >/dev/null 2>&1 || true ;;
            prev|previous) soloist ctl prev >/dev/null 2>&1 || true ;;
            activate) soloist ctl activate >/dev/null 2>&1 || true ;;
        esac
        refresh_waybar
        exit 0
    fi
fi

# Fallback to MPRIS
case "$ACTION" in
    play-pause)    playerctl play-pause >/dev/null 2>&1 || true ;;
    next)          playerctl next >/dev/null 2>&1 || true ;;
    prev|previous) playerctl previous >/dev/null 2>&1 || true ;;
esac
