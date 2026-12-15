#!/usr/bin/env bash
# Clamshell mode handler for Sway
# Disables eDP-1 when lid closes with an external monitor connected;
# locks & suspends if no external monitor is attached.

set -u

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
    logger -t sway-clamshell "Lid opened: enabling eDP-1"
    swaymsg output eDP-1 enable >/dev/null 2>&1
}

case "${1:-check}" in
    close) handle_close ;;
    open)  handle_open ;;
    check)
        if is_lid_closed; then
            handle_close
        else
            handle_open
        fi
        ;;
    *)
        echo "Usage: $0 {close|open|check}" >&2
        exit 1
        ;;
esac
