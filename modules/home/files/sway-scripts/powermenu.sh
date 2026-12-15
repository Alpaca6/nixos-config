#!/usr/bin/env bash
# Rofi power menu

set -euo pipefail

OPTIONS="󰌾  Lock\n󰤄  Suspend\n󰍃  Logout\n󰜉  Reboot\n󰐥  Shutdown"
CHOICE="$(printf '%b' "$OPTIONS" | rofi -dmenu -i -p 'POWER')"

case "$CHOICE" in
    *Lock*)     ~/.config/sway/scripts/lock.sh ;;
    *Suspend*)  systemctl suspend ;;
    *Logout*)   swaymsg exit ;;
    *Reboot*)   systemctl reboot ;;
    *Shutdown*) systemctl poweroff ;;
esac
