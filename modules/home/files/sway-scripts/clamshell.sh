#!/usr/bin/env bash
# Clamshell mode handler

set -u

STATE_FILE="$HOME/.cache/sway/edp_manual_off"
mkdir -p "$(dirname "$STATE_FILE")"

get_external_monitors() {
    local ext=()
    for f in /sys/class/drm/*/status; do
        [[ -f "$f" ]] || continue
        case "$f" in
            *eDP*) continue ;;
            *)
                if [ "$(< "$f")" = "connected" ]; then
                    local d
                    d=$(basename "$(dirname "$f")")
                    ext+=("${d#*-}")
                fi
                ;;
        esac
    done
    echo "${ext[@]}"
}

is_lid_closed() {
    grep -q "closed" /proc/acpi/button/lid/*/state 2>/dev/null
}

handle_close() {
    local externals
    read -ra externals <<< "$(get_external_monitors)"
    if [ "${#externals[@]}" -gt 0 ]; then
        logger -t sway-clamshell "Lid closed with external monitor(s) (${externals[*]}): disabling eDP-1"
        swaymsg output eDP-1 disable >/dev/null 2>&1
    else
        logger -t sway-clamshell "Lid closed with no external monitor: locking and suspending"
        loginctl lock-session
        systemctl suspend
    fi
}

handle_open() {
    rm -f "$STATE_FILE"
    logger -t sway-clamshell "Lid opened: enabling eDP-1"
    swaymsg output eDP-1 enable >/dev/null 2>&1
}

handle_toggle() {
    local active
    active="$(swaymsg -t get_outputs 2>/dev/null | jq -r '.[] | select(.name == "eDP-1") | .active' 2>/dev/null || true)"
    if [ "$active" = "true" ]; then
        local externals
        read -ra externals <<< "$(get_external_monitors)"
        if [ "${#externals[@]}" -gt 0 ]; then
            touch "$STATE_FILE"
            swaymsg output eDP-1 disable >/dev/null 2>&1
            notify-send -a "Display" "Laptop Display Off" "Using external monitor(s): ${externals[*]}"
        else
            notify-send -a "Display" "Cannot Disable Display" "No external monitor connected."
        fi
    else
        rm -f "$STATE_FILE"
        swaymsg output eDP-1 enable >/dev/null 2>&1
        notify-send -a "Display" "Laptop Display On" "Extended display mode restored."
    fi
}

case "${1:-check}" in
    close)  handle_close ;;
    open)   handle_open ;;
    toggle) handle_toggle ;;
    check)
        if is_lid_closed; then
            handle_close
        elif [ -f "$STATE_FILE" ]; then
            local_externals=()
            read -ra local_externals <<< "$(get_external_monitors)"
            if [ "${#local_externals[@]}" -gt 0 ]; then
                swaymsg output eDP-1 disable >/dev/null 2>&1
            else
                handle_open
            fi
        else
            handle_open
        fi
        ;;
    *)
        echo "Usage: $0 {close|open|toggle|check}" >&2
        exit 1
        ;;
esac
