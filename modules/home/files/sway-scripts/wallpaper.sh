#!/usr/bin/env bash
# Wallpaper switcher and Matugen theme updater
# Usage: wallpaper.sh [--restore | --random | --pick | /path/to/image]

set -euo pipefail

WALLPAPER_DIR="$HOME/Pictures/wallpapers"
CACHE_DIR="$HOME/.cache/sway"
CACHE_FILE="$CACHE_DIR/current_wallpaper"
DEFAULT_WP="$WALLPAPER_DIR/amazing-nature-mountain.jpg"

mkdir -p "$CACHE_DIR"

apply_wallpaper() {
    local img="$1"
    local run_theming="${2:-true}"

    if [ ! -f "$img" ]; then
        echo "Wallpaper not found: $img" >&2
        exit 1
    fi

    echo "$img" > "$CACHE_FILE"

    # Apply wallpaper
    pkill -x .swaybg-wrapped 2>/dev/null || true
    pkill -x swaybg 2>/dev/null || true
    setsid -f swaybg -i "$img" -m fill >/dev/null 2>&1

    if [ "$run_theming" = "true" ]; then
        # Regenerate Matugen palette
        if command -v matugen >/dev/null 2>&1; then
            matugen image "$img" --source-color-index 0 -m dark >/dev/null 2>&1 || true
        fi

        # Reload themed apps
        makoctl reload >/dev/null 2>&1 || true
        pkill -SIGUSR2 -x .waybar-wrapped 2>/dev/null || pkill -SIGUSR2 -x waybar 2>/dev/null || true
        swaymsg reload >/dev/null 2>&1 || true
        ~/.config/sway/scripts/clamshell.sh check >/dev/null 2>&1 || true
    fi
}

case "${1:---pick}" in
    --restore)
        if [ -f "$CACHE_FILE" ] && [ -f "$(cat "$CACHE_FILE")" ]; then
            WP="$(cat "$CACHE_FILE")"
        else
            WP="$DEFAULT_WP"
        fi
        apply_wallpaper "$WP" false
        ;;
    --random)
        WP="$(find -L "$WALLPAPER_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | shuf -n 1)"
        [ -n "$WP" ] && apply_wallpaper "$WP" true
        ;;
    --pick)
        THUMB_DIR="$CACHE_DIR/thumbs"
        mkdir -p "$THUMB_DIR"

        CHOICE="$(
            while IFS= read -r img; do
                name="$(basename "$img")"
                src="$(readlink -f "$img")"
                thumb="$THUMB_DIR/${name}.jpg"
                if [ ! -f "$thumb" ] || [ "$src" -nt "$thumb" ]; then
                    python3 -c '
import sys, gi
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf
src, dst = sys.argv[1], sys.argv[2]
pb = GdkPixbuf.Pixbuf.new_from_file_at_scale(src, 480, 270, True)
pb.savev(dst, "jpeg", ["quality"], ["82"])
' "$src" "$thumb" 2>/dev/null || thumb="$src"
                fi
                printf '%s\0icon\x1f%s\n' "$name" "$thumb"
            done < <(find -L "$WALLPAPER_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | sort) \
            | rofi -dmenu -i -show-icons -scroll-method 0 -p 'WALLPAPER' \
                -theme-str '
                    window { width: 58em; height: 38em; }
                    listview { columns: 3; lines: 2; flow: horizontal; spacing: 10px; fixed-columns: true; }
                    element { orientation: vertical; padding: 6px; border: 1px; border-color: transparent; }
                    element selected.normal { border-color: @primary; background-color: @surface-container; }
                    element-icon { size: 15em; horizontal-align: 0.5; }
                    element-text { enabled: false; }
                    mode-switcher { enabled: false; }
                '
        )"
        [ -n "$CHOICE" ] && apply_wallpaper "$WALLPAPER_DIR/$CHOICE" true
        ;;
    *)
        apply_wallpaper "$1" true
        ;;
esac
