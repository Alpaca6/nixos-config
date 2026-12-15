#!/usr/bin/env bash
# Toggle Soloist Spotify Connect + MPRIS bridge on/off
set -euo pipefail

if systemctl --user is-active --quiet soloist.service; then
    systemctl --user stop soloist-mpris.service soloist.service
    if [ -f /tmp/waybar-media-popup.pid ]; then
        kill -USR1 "$(cat /tmp/waybar-media-popup.pid)" 2>/dev/null || true
    fi
    notify-send -a "Soloist" "Soloist stopped" "Spotify Connect daemon stopped."
else
    systemctl --user start soloist.service soloist-mpris.service
    notify-send -a "Soloist" "Soloist started" "Connect Spotify to '$(hostname)'."
fi
