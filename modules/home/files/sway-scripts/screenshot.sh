#!/usr/bin/env bash
# Lightweight screenshot & snipping helper for Sway (grim + slurp + satty + wl-copy)
# Usage: screenshot.sh [--full | --area | --copy-area | --edit]

set -euo pipefail

SAVE_DIR="$HOME/Pictures"
mkdir -p "$SAVE_DIR"
FILE="$SAVE_DIR/screenshot_$(date +%Y%m%d_%H%M%S).png"

case "${1:---area}" in
    --full)
        grim "$FILE"
        wl-copy < "$FILE"
        notify-send -a "Screenshot" "Screenshot saved" "$FILE"
        ;;
    --area)
        REGION="$(slurp -b '#00000080' -c '#888888ff' -w 1)" || exit 0
        [ -z "$REGION" ] && exit 0
        grim -g "$REGION" "$FILE"
        wl-copy < "$FILE"
        notify-send -a "Screenshot" "Screenshot saved" "$FILE"
        ;;
    --copy-area)
        REGION="$(slurp -b '#00000080' -c '#888888ff' -w 1)" || exit 0
        [ -z "$REGION" ] && exit 0
        grim -g "$REGION" - | wl-copy
        notify-send -a "Screenshot" "Screenshot copied" "Copied to clipboard."
        ;;
    --edit|--snip)
        REGION="$(slurp -b '#00000080' -c '#888888ff' -w 1)" || exit 0
        [ -z "$REGION" ] && exit 0
        grim -g "$REGION" - | satty \
            --filename - \
            --output-filename "$SAVE_DIR/screenshot_%Y%m%d_%H%M%S.png" \
            --copy-command wl-copy \
            --initial-tool arrow \
            --corner-roundness 0 \
            --no-window-decoration \
            --font-family "JetBrainsMono Nerd Font" \
            --actions-on-enter save-to-clipboard \
            --actions-on-escape exit \
            --early-exit copy
        ;;
    *)
        echo "Usage: $0 {--full|--area|--copy-area|--edit}" >&2
        exit 1
        ;;
esac
