#!/usr/bin/env bash
# Clamshell logind inhibitor daemon for Sway
# Prevents systemd-logind from unconditionally suspending on lid close,
# allowing Sway's bindswitch lid handler to manage clamshell mode dynamically.

if pgrep -f "systemd-inhibit --what=handle-lid-switch" >/dev/null; then
    exit 0
fi

exec systemd-inhibit --what=handle-lid-switch --who="Sway Clamshell" --why="Dynamic clamshell management in Sway" sleep infinity
