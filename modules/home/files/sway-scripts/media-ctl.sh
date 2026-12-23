#!/usr/bin/env bash
# Media control (Plexamp / Soloist / MPRIS fallback)
set -euo pipefail

ACTION="${1:-play-pause}"

refresh_waybar() {
    pkill -RTMIN+9 -x .waybar-wrapped 2>/dev/null || pkill -RTMIN+9 -x waybar 2>/dev/null || true
}

ctrl_plexamp() {
    case "$ACTION" in
        play-pause)    playerctl -p Plexamp play-pause >/dev/null 2>&1 || true ;;
        next)          playerctl -p Plexamp next >/dev/null 2>&1 || true ;;
        prev|previous) playerctl -p Plexamp previous >/dev/null 2>&1 || true ;;
    esac
    refresh_waybar
    exit 0
}

ctrl_soloist() {
    local status="$1"
    case "$ACTION" in
        play-pause)
            if [ "$status" = "playing" ]; then
                soloist ctl pause >/dev/null 2>&1 || true
            else
                soloist ctl play >/dev/null 2>&1 || true
            fi
            ;;
        next)          soloist ctl next >/dev/null 2>&1 || true ;;
        prev|previous) soloist ctl prev >/dev/null 2>&1 || true ;;
        activate)      soloist ctl activate >/dev/null 2>&1 || true ;;
    esac
    refresh_waybar
    exit 0
}

PLEX_STATUS="$(playerctl -p Plexamp status 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
SOLO_STATUS=""
if systemctl --user is-active --quiet soloist.service; then
    SOLO_STATUS="$(soloist ctl now --json 2>/dev/null | jq -r '.status // empty' || true)"
fi

[ "$PLEX_STATUS" = "playing" ] && ctrl_plexamp
[ "$SOLO_STATUS" = "playing" ] && ctrl_soloist "$SOLO_STATUS"
[ "$PLEX_STATUS" = "paused" ] && ctrl_plexamp
[ "$SOLO_STATUS" = "paused" ] && ctrl_soloist "$SOLO_STATUS"

# Fallback to MPRIS
case "$ACTION" in
    play-pause)    playerctl play-pause >/dev/null 2>&1 || true ;;
    next)          playerctl next >/dev/null 2>&1 || true ;;
    prev|previous) playerctl previous >/dev/null 2>&1 || true ;;
esac
