#!/usr/bin/env bash
# Toggle Bluetooth power via BlueZ
set -euo pipefail

get_adapter() {
    busctl tree --list org.bluez 2>/dev/null | grep -m1 -E '^/org/bluez/hci[0-9]+$' || true
}

is_powered() {
    local adapter="$1"
    [ -n "$adapter" ] && [ "$(busctl get-property org.bluez "$adapter" org.bluez.Adapter1 Powered 2>/dev/null || echo 'b false')" = "b true" ]
}

turn_on() {
    rfkill unblock bluetooth 2>/dev/null || true
    for _ in $(seq 30); do
        ADAPTER="$(get_adapter)"
        if [ -n "$ADAPTER" ] && busctl set-property org.bluez "$ADAPTER" org.bluez.Adapter1 Powered b true 2>/dev/null; then
            break
        fi
        sleep 0.1
    done
    notify-send -a "Bluetooth" "Bluetooth On" "Adapter active. Right-click widget to manage devices."
}

ADAPTER="$(get_adapter)"

if [ "${1:-toggle}" = "on" ]; then
    if is_powered "$ADAPTER"; then
        notify-send -a "Bluetooth" "Bluetooth On" "Adapter is already active."
    else
        turn_on
    fi
    exit 0
fi

if is_powered "$ADAPTER"; then
    CHOICE="$(printf 'Cancel\nTurn off Bluetooth' | rofi -dmenu -i -p 'BLUETOOTH' \
        -theme-str 'window { width: 24em; height: 10em; } listview { lines: 2; } mode-switcher { enabled: false; }' || true)"
    [ "$CHOICE" = "Turn off Bluetooth" ] || exit 0
    busctl set-property org.bluez "$ADAPTER" org.bluez.Adapter1 Powered b false 2>/dev/null || true
    notify-send -a "Bluetooth" "Bluetooth Off" "Bluetooth adapter powered down."
else
    turn_on
fi
