#!/usr/bin/env python3
import html
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
sys.path.insert(0, str(Path.home() / ".config" / "waybar" / "scripts"))
import soloist_helper as sh


def truncate(text, max_len=32):
    return text if len(text) <= max_len else text[: max_len - 1] + "…"


def main():
    state = sh.get_state(fetch_remote_meta=True)
    if not state.get("running"):
        print(json.dumps({"text": "", "class": "inactive"}))
        return

    status = state.get("status", "stopped")
    dev = state.get("device_name", "NixOS")

    if status not in ("playing", "paused") or not state.get("uri"):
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

    title = state.get("title") or state.get("context") or "Spotify"
    artist = state.get("artist") or ""
    album = state.get("album") or ""
    is_active = state.get("is_active", False)

    label = f"{artist} - {title}" if artist else title
    escaped = html.escape(truncate(label, 32))

    # Distinct glyph when controlling remote device (e.g. iPhone) vs local laptop audio
    src_icon = "" if is_active else ""

    if status == "playing":
        text = f"{src_icon} 󰐊 {escaped}"
        cls = "playing" if is_active else "playing remote"
    else:
        text = f"{src_icon} 󰏤 <i>{escaped}</i>"
        cls = "paused" if is_active else "paused remote"

    where = dev if is_active else "Remote device (via Soloist)"
    tooltip_lines = [f"{src_icon} {where} ({status.capitalize()})", f"Title: {title}"]
    if artist:
        tooltip_lines.append(f"Artist: {artist}")
    if album:
        tooltip_lines.append(f"Album: {album}")
    elif state.get("context"):
        tooltip_lines.append(f"Context: {state['context']}")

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
