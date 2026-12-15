#!/usr/bin/env bash
# Do-Not-Disturb toggle & Waybar JSON status helper for mako
set -euo pipefail

is_dnd() {
    command -v makoctl >/dev/null 2>&1 && makoctl mode 2>/dev/null | grep -qx 'do-not-disturb'
}

case "${1:-toggle}" in
    status)
        if is_dnd; then
            printf '{"text":"󰂛 DND","class":"dnd","tooltip":"Do Not Disturb enabled\\nClick to resume notifications"}\n'
        else
            printf '{"text":"󰂚","class":"normal","tooltip":"Notifications active\\nClick to enable Do Not Disturb"}\n'
        fi
        ;;
    toggle)
        if command -v makoctl >/dev/null 2>&1; then
            makoctl mode -t do-not-disturb >/dev/null 2>&1 || true
            pkill -RTMIN+8 -x .waybar-wrapped 2>/dev/null || pkill -RTMIN+8 -x waybar 2>/dev/null || true
        fi
        ;;
    *)
        echo "Usage: $0 {status|toggle}" >&2
        exit 1
        ;;
esac
