#!/usr/bin/env bash
# Toggle Soloist Spotify Connect + MPRIS bridge on/off
set -euo pipefail

if systemctl --user is-active --quiet soloist.service; then
    systemctl --user stop soloist-mpris.service soloist.service 2>/dev/null || true
    if [ -f /tmp/waybar-media-popup.pid ]; then
        kill -USR1 "$(cat /tmp/waybar-media-popup.pid)" 2>/dev/null || true
    fi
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
    notify-send -a "Soloist" "Soloist started" "Connect Spotify to '$(hostname)'."
fi
