#!/usr/bin/env python3
import html
import json
import os
import subprocess
from pathlib import Path


def run(cmd):
    try:
        return subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""


def get_device_name():
    env_file = Path.home() / ".config" / "soloist" / "env"
    if env_file.is_file():
        try:
            for line in env_file.read_text().splitlines():
                if line.startswith("SOLOIST_DEVICE_NAME="):
                    val = line.split("=", 1)[1].strip().strip('"').strip("'")
                    if val:
                        return val
        except Exception:
            pass
    return os.uname().nodename


def is_soloist_active():
    return (
        subprocess.run(
            ["systemctl", "--user", "is-active", "--quiet", "soloist.service"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ).returncode
        == 0
    )


def truncate(text, max_len=30):
    return text if len(text) <= max_len else text[: max_len - 1] + "…"


def main():
    if not is_soloist_active():
        print(json.dumps({"text": "", "class": "inactive"}))
        return

    dev = get_device_name()
    status = run(["playerctl", "-p", "soloist", "status"]).lower()

    if not status or status == "stopped":
        print(
            json.dumps(
                {
                    "text": " 󰓛 Soloist (Idle)",
                    "class": "stopped",
                    "tooltip": f"Soloist (Idle)\nNot playing — connect Spotify to '{dev}'",
                }
            )
        )
        return

    title = run(["playerctl", "-p", "soloist", "metadata", "xesam:title"]) or "Unknown Title"
    artist = run(["playerctl", "-p", "soloist", "metadata", "xesam:artist"])
    album = run(["playerctl", "-p", "soloist", "metadata", "xesam:album"])

    label = f"{artist} - {title}" if artist else title
    escaped = html.escape(truncate(label, 32))

    if status == "playing":
        text = f" 󰐊 {escaped}"
        cls = "playing"
    else:
        text = f" 󰏤 <i>{escaped}</i>"
        cls = "paused"

    tooltip_lines = [f" Soloist ({status.capitalize()})", f"Title: {title}"]
    if artist:
        tooltip_lines.append(f"Artist: {artist}")
    if album:
        tooltip_lines.append(f"Album: {album}")

    print(
        json.dumps(
            {
                "text": text,
                "class": cls,
                "tooltip": "\n".join(tooltip_lines),
            }
        )
    )


if __name__ == "__main__":
    main()
