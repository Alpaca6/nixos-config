#!/usr/bin/env bash
# Lock screen helper for Sway
set -euo pipefail

CACHE_FILE="$HOME/.cache/sway/current_wallpaper"

if command -v swaylock >/dev/null 2>&1; then
    (pgrep -x .swaylock-wrapped >/dev/null || pgrep -x swaylock >/dev/null) && exit 0
    if [ -f "$CACHE_FILE" ] && [ -f "$(cat "$CACHE_FILE")" ]; then
        exec swaylock -i "$(cat "$CACHE_FILE")"
    else
        exec swaylock
    fi
fi
