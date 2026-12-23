#!/usr/bin/env python3
"""Shared Soloist state, metadata caching, and remote control helper."""

import html
import json
import os
import re
import subprocess
import time
import urllib.parse
import urllib.request
from pathlib import Path

META_CACHE_DIR = Path.home() / ".cache" / "waybar" / "track_meta"
META_CACHE_DIR.mkdir(parents=True, exist_ok=True)


def run(cmd, timeout=3):
    try:
        return subprocess.check_output(
            cmd, text=True, stderr=subprocess.DEVNULL, timeout=timeout
        ).strip()
    except Exception:
        return ""


def is_soloist_active():
    return (
        subprocess.run(
            ["systemctl", "--user", "is-active", "--quiet", "soloist.service"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ).returncode
        == 0
    )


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


def parse_spotify_uri(uri):
    """Parse 'spotify:track:<id>' -> ('track', '<id>')."""
    if not uri or not uri.startswith("spotify:"):
        return None, None
    parts = uri.split(":")
    if len(parts) >= 3:
        return parts[1], parts[2]
    return None, None


def _http_get(url, timeout=2.5):
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) soloist-waybar/1.0"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", errors="replace")


def fetch_track_metadata(uri):
    """Return cached or freshly fetched {title, artist, album, art_url} for a Spotify URI."""
    kind, item_id = parse_spotify_uri(uri)
    if not kind or not item_id:
        return {}

    cache_file = META_CACHE_DIR / f"{kind}_{item_id}.json"
    if cache_file.is_file():
        try:
            return json.loads(cache_file.read_text())
        except Exception:
            pass

    meta = {"title": "", "artist": "", "album": "", "art_url": ""}
    web_url = f"https://open.spotify.com/{kind}/{item_id}"

    # Spotify oEmbed
    try:
        oembed_url = (
            "https://open.spotify.com/oembed?url="
            + urllib.parse.quote(web_url, safe="")
        )
        data = json.loads(_http_get(oembed_url, timeout=2.5))
        meta["title"] = html.unescape(data.get("title", "")).strip()
        meta["art_url"] = data.get("thumbnail_url", "").strip()
    except Exception:
        pass

    # OpenGraph metadata
    try:
        page = _http_get(web_url, timeout=2.5)
        og_title = re.search(
            r'<meta\s+property="og:title"\s+content="([^"]+)"', page
        )
        og_desc = re.search(
            r'<meta\s+property="og:description"\s+content="([^"]+)"', page
        )
        if og_title and not meta["title"]:
            meta["title"] = html.unescape(og_title.group(1)).strip()
        if og_desc:
            desc = html.unescape(og_desc.group(1)).strip()
            # Format: "Artist · Album · Song · 2022" or "Artist · Single · 2024"
            parts = [p.strip() for p in desc.split("·") if p.strip()]
            if parts:
                meta["artist"] = parts[0]
            if len(parts) >= 2 and parts[1].lower() not in (
                "song",
                "single",
                "album",
                "ep",
                "podcast",
                "episode",
            ):
                meta["album"] = parts[1]
    except Exception:
        pass

    if meta["title"] or meta["art_url"]:
        try:
            cache_file.write_text(json.dumps(meta))
        except Exception:
            pass

    return meta


def _mpris_metadata():
    """Fast local MPRIS metadata when soloist is the active device."""
    title = run(["playerctl", "-p", "soloist", "metadata", "xesam:title"], timeout=1)
    if not title:
        return None
    return {
        "title": title,
        "artist": run(
            ["playerctl", "-p", "soloist", "metadata", "xesam:artist"], timeout=1
        ),
        "album": run(
            ["playerctl", "-p", "soloist", "metadata", "xesam:album"], timeout=1
        ),
        "art_url": run(
            ["playerctl", "-p", "soloist", "metadata", "mpris:artUrl"], timeout=1
        ),
    }


def is_plexamp_active():
    players = run(["playerctl", "-l"], timeout=1)
    return "Plexamp" in players.splitlines()


def is_player_active():
    return is_soloist_active() or is_plexamp_active()


def _get_plexamp_state():
    """Query Plexamp MPRIS state via playerctl."""
    raw_status = run(["playerctl", "-p", "Plexamp", "status"], timeout=1).lower()
    if not raw_status:
        return None

    status = raw_status if raw_status in ("playing", "paused") else "stopped"
    meta_raw = run(
        [
            "playerctl",
            "-p",
            "Plexamp",
            "metadata",
            "--format",
            "{{xesam:title}}\t{{xesam:artist}}\t{{xesam:album}}\t{{mpris:length}}\t{{position}}\t{{mpris:artUrl}}",
        ],
        timeout=1,
    )
    parts = meta_raw.split("\t") if meta_raw else []
    while len(parts) < 6:
        parts.append("")
    title, artist, album, len_us, pos_us, art_url = parts[:6]

    try:
        duration_sec = int(len_us) / 1_000_000.0 if len_us else 0.0
    except ValueError:
        duration_sec = 0.0
    try:
        position_sec = int(pos_us) / 1_000_000.0 if pos_us else 0.0
    except ValueError:
        position_sec = 0.0

    return {
        "backend": "plexamp",
        "running": True,
        "status": status,
        "is_active": True,
        "uri": title or ("plexamp" if status in ("playing", "paused") else ""),
        "position_sec": position_sec,
        "duration_sec": duration_sec,
        "context": album,
        "device_name": "Plexamp",
        "title": title,
        "artist": artist,
        "album": album,
        "art_url": art_url,
    }


def _get_soloist_state(fetch_remote_meta=True):
    """Query soloist ctl now --json and return normalized playback state dict."""
    if not is_soloist_active():
        return None

    raw = run(["soloist", "ctl", "now", "--json"], timeout=2)
    if not raw:
        return {
            "backend": "soloist",
            "running": True,
            "status": "stopped",
            "is_active": False,
            "device_name": get_device_name(),
        }

    try:
        data = json.loads(raw)
    except Exception:
        return {
            "backend": "soloist",
            "running": True,
            "status": "stopped",
            "is_active": False,
            "device_name": get_device_name(),
        }

    status = (data.get("status") or "stopped").lower()
    is_active = bool(data.get("is_active", False))
    item = data.get("item") or {}
    uri = item.get("uri") or ""
    duration_ms = (
        (item.get("decorations") or {}).get("playback") or {}
    ).get("duration_ms") or 0

    pos_obj = data.get("position") or {}
    pos_ms = pos_obj.get("position_ms") or 0
    ts_ms = pos_obj.get("timestamp_ms") or 0
    speed = pos_obj.get("speed") or 0
    if status == "playing" and ts_ms > 0 and speed > 0:
        elapsed = max(0, int(time.time() * 1000) - ts_ms)
        pos_ms = min(duration_ms, pos_ms + int(elapsed * speed)) if duration_ms else pos_ms + int(elapsed * speed)

    ctx_name = (
        ((data.get("context") or {}).get("decorations") or {}).get("identity") or {}
    ).get("name") or ""

    state = {
        "backend": "soloist",
        "running": True,
        "status": status,
        "is_active": is_active,
        "uri": uri,
        "position_sec": pos_ms / 1000.0,
        "duration_sec": duration_ms / 1000.0,
        "context": ctx_name,
        "device_name": get_device_name(),
        "title": "",
        "artist": "",
        "album": "",
        "art_url": "",
    }

    if status in ("playing", "paused") and uri:
        meta = None
        if is_active:
            meta = _mpris_metadata()
        if not meta or not meta.get("title"):
            kind, item_id = parse_spotify_uri(uri)
            cache_file = META_CACHE_DIR / f"{kind}_{item_id}.json" if kind and item_id else None
            if cache_file and cache_file.is_file():
                try:
                    meta = json.loads(cache_file.read_text())
                except Exception:
                    meta = None
            elif fetch_remote_meta:
                meta = fetch_track_metadata(uri)
        if meta:
            state["title"] = meta.get("title") or ""
            state["artist"] = meta.get("artist") or ""
            state["album"] = meta.get("album") or ""
            state["art_url"] = meta.get("art_url") or ""

    return state


def get_state(fetch_remote_meta=True):
    """Return active media state across Plexamp (MPRIS) and Soloist."""
    plexamp = _get_plexamp_state()
    soloist = _get_soloist_state(fetch_remote_meta=fetch_remote_meta)

    if plexamp and plexamp.get("status") == "playing":
        return plexamp
    if soloist and soloist.get("status") == "playing":
        return soloist
    if plexamp and plexamp.get("status") == "paused":
        return plexamp
    if soloist and soloist.get("status") == "paused":
        return soloist
    if soloist:
        return soloist
    if plexamp:
        return plexamp
    return {"running": False, "status": "stopped", "is_active": False}


def refresh_waybar():
    subprocess.run(
        ["pkill", "-RTMIN+9", "-x", ".waybar-wrapped"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def control(action):
    """Send a playback command to the active backend (Plexamp or Soloist)."""
    st = get_state(fetch_remote_meta=False)
    backend = st.get("backend")

    if backend == "plexamp":
        cmd_map = {
            "play-pause": "play-pause",
            "play": "play",
            "pause": "pause",
            "next": "next",
            "prev": "previous",
        }
        cmd = cmd_map.get(action)
        if cmd:
            subprocess.run(
                ["playerctl", "-p", "Plexamp", cmd],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=3,
            )
    elif backend == "soloist":
        if action == "play-pause":
            cmd = "pause" if st.get("status") == "playing" else "play"
            subprocess.run(
                ["soloist", "ctl", cmd],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=3,
            )
        elif action in ("play", "pause", "next", "prev", "activate", "deactivate"):
            subprocess.run(
                ["soloist", "ctl", action],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=3,
            )
    refresh_waybar()
