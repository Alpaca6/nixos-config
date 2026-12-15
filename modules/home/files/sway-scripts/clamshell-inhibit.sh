#!/usr/bin/env bash
# Inhibit logind lid suspend so Sway handles clamshell mode

if pgrep -f "systemd-inhibit --what=handle-lid-switch" >/dev/null; then
    exit 0
fi

exec systemd-inhibit --what=handle-lid-switch --who="Sway Clamshell" --why="Dynamic clamshell management in Sway" sleep infinity
