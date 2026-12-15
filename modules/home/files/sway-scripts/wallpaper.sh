#!/usr/bin/env bash
# Wallpaper switcher + Matugen palette updater for Sway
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

    # Set wallpaper via lightweight swaybg
    pkill -x .swaybg-wrapped 2>/dev/null || true
    pkill -x swaybg 2>/dev/null || true
    setsid -f swaybg -i "$img" -m fill >/dev/null 2>&1

    if [ "$run_theming" = "true" ]; then
        # Update Matugen colors (Sway, Swaylock, Waybar, Rofi, Kitty, Mako, GTK, btop)
        if command -v matugen >/dev/null 2>&1; then
            matugen image "$img" --source-color-index 0 -m dark >/dev/null 2>&1 || true
        fi

        # Reload Mako, Waybar CSS, and Sway borders
        makoctl reload >/dev/null 2>&1 || true
        pkill -SIGUSR2 -x .waybar-wrapped 2>/dev/null || pkill -SIGUSR2 -x waybar 2>/dev/null || true
        swaymsg reload >/dev/null 2>&1 || true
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
        WP="$(find "$WALLPAPER_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | shuf -n 1)"
        [ -n "$WP" ] && apply_wallpaper "$WP" true
        ;;
    --pick)
        CHOICE="$(find "$WALLPAPER_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -printf '%f\n' | sort | rofi -dmenu -i -p 'WALLPAPER')"
        [ -n "$CHOICE" ] && apply_wallpaper "$WALLPAPER_DIR/$CHOICE" true
        ;;
    *)
        apply_wallpaper "$1" true
        ;;
esac
