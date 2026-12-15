#!/usr/bin/env bash
# Toggle Soloist Spotify Connect + MPRIS bridge on/off
set -euo pipefail

refresh_waybar() {
    pkill -RTMIN+9 -x .waybar-wrapped 2>/dev/null || pkill -RTMIN+9 -x waybar 2>/dev/null || true
}

get_device_name() {
    if [ -f "$HOME/.config/soloist/env" ]; then
        local val
        val=$(grep -m1 '^SOLOIST_DEVICE_NAME=' "$HOME/.config/soloist/env" | cut -d= -f2- | tr -d "\"'")
        [ -n "$val" ] && { echo "$val"; return; }
    fi
    hostname
}

if systemctl --user is-active --quiet soloist.service; then
    systemctl --user stop soloist-mpris.service soloist.service 2>/dev/null || true
    if [ -f /tmp/waybar-media-popup.pid ]; then
        kill -USR1 "$(cat /tmp/waybar-media-popup.pid)" 2>/dev/null || true
    fi
    refresh_waybar
    notify-send -a "Soloist" "Soloist stopped" "Spotify Connect daemon stopped."
else
    if [ ! -f "$HOME/.config/soloist/env" ]; then
        notify-send -u critical -a "Soloist" "Soloist not configured" \
            "Create ~/.config/soloist/env with SOLOIST_API_KEY=..."
        exit 1
    fi
    systemctl --user start soloist.service
    if [ -x "$HOME/.local/bin/soloist-mpris" ]; then
        systemctl --user start soloist-mpris.service
    fi
    refresh_waybar
    notify-send -a "Soloist" "Soloist started" "Connect Spotify to '$(get_device_name)'."
fi
