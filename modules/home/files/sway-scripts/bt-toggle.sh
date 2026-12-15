#!/usr/bin/env bash
# Toggle Bluetooth radio power on/off cleanly without sudo (uses rfkill + BlueZ D-Bus)
set -euo pipefail

is_powered() {
    [ "$(busctl get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered 2>/dev/null || echo 'b false')" = "b true" ]
}

if is_powered; then
    busctl set-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered b false 2>/dev/null || true
    rfkill block bluetooth 2>/dev/null || true
    notify-send -a "Bluetooth" "Bluetooth Off" "Bluetooth adapter powered down."
else
    rfkill unblock bluetooth 2>/dev/null || true
    for _ in $(seq 20); do
        busctl set-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered b true 2>/dev/null && break
        sleep 0.1
    done
    notify-send -a "Bluetooth" "Bluetooth On" "Adapter active. Right-click tray to pair."
fi
