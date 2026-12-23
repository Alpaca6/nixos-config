#!/usr/bin/env python3
import hashlib
import os
import signal
import sys
import threading
import urllib.parse
import urllib.request
from pathlib import Path

import cairo

sys.path.insert(0, str(Path(__file__).parent))
sys.path.insert(0, str(Path.home() / ".config" / "waybar" / "scripts"))
import soloist_helper as sh

# Single-instance toggle
PID_FILE = Path("/tmp/waybar-media-popup.pid")
if PID_FILE.exists():
    try:
        old_pid = int(PID_FILE.read_text().strip())
        if old_pid != os.getpid():
            os.kill(old_pid, signal.SIGUSR1)
            sys.exit(0)
    except ProcessLookupError:
        PID_FILE.unlink(missing_ok=True)
    except Exception:
        PID_FILE.unlink(missing_ok=True)

if not sh.is_player_active():
    sys.exit(0)

PID_FILE.write_text(str(os.getpid()))

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk, GtkLayerShell

CACHE_DIR = Path.home() / ".cache" / "waybar" / "album_art"
CACHE_DIR.mkdir(parents=True, exist_ok=True)


class BackdropWindow(Gtk.Window):
    """Fullscreen transparent layer to capture outside clicks."""

    def __init__(self, monitor, on_click_callback):
        super().__init__()
        self.on_click_callback = on_click_callback

        GtkLayerShell.init_for_window(self)
        if monitor:
            GtkLayerShell.set_monitor(self, monitor)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.TOP)
        GtkLayerShell.set_exclusive_zone(self, -1)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.BOTTOM, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.LEFT, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.RIGHT, True)
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.NONE)
        GtkLayerShell.set_namespace(self, "media-popup-backdrop")

        self.set_name("media-popup-backdrop")
        screen = Gdk.Screen.get_default()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)
        self.set_app_paintable(True)
        self.connect("draw", self.on_draw)

        self.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        self.connect("button-press-event", self.on_press)

    def on_draw(self, widget, cr):
        cr.set_source_rgba(0, 0, 0, 0)
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.paint()
        return False

    def on_press(self, widget, event):
        if self.on_click_callback:
            self.on_click_callback()
        return True


class MediaPopup(Gtk.Window):
    def __init__(self, backdrops=None):
        super().__init__()
        self.backdrops = backdrops or []

        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.LEFT, True)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, 34)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.LEFT, 320)
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.ON_DEMAND)
        GtkLayerShell.set_namespace(self, "soloist-media-popup")

        self.set_title("Soloist Media Interface")
        self.set_resizable(False)

        self.is_hovered = False
        self.dismiss_timer_id = None
        self.is_closing = False
        self.current_art_url = None
        self.fetching_uri = None

        self.add_events(
            Gdk.EventMask.ENTER_NOTIFY_MASK
            | Gdk.EventMask.LEAVE_NOTIFY_MASK
            | Gdk.EventMask.POINTER_MOTION_MASK
        )

        self.connect("destroy", self.on_destroy)
        self.connect("key-press-event", self.on_key_press)
        self.connect("enter-notify-event", self.on_enter_notify)
        self.connect("leave-notify-event", self.on_leave_notify)

        signal.signal(signal.SIGUSR1, lambda s, f: GLib.idle_add(self.smooth_close))
        signal.signal(signal.SIGTERM, lambda s, f: GLib.idle_add(self.smooth_close))

        self.setup_ui()
        self.load_styles()
        self.update_info()
        self.start_dismiss_timer(3.0)
        GLib.timeout_add(1000, self.update_info)

    def setup_ui(self):
        main_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        main_box.set_name("popup-container")
        self.add(main_box)

        # Left: Album Art Frame
        self.art_frame = Gtk.Box()
        self.art_frame.set_name("album-art-frame")
        self.art_frame.set_size_request(96, 96)

        self.img_art = Gtk.Image()
        self.img_art.set_name("album-art")
        self.art_frame.pack_start(self.img_art, True, True, 0)
        self.set_placeholder_art()
        main_box.pack_start(self.art_frame, False, False, 0)

        # Right: Details & Controls
        details_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        details_box.set_name("details-box")
        main_box.pack_start(details_box, True, True, 0)

        meta_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        meta_box.set_name("meta-box")
        details_box.pack_start(meta_box, False, False, 0)

        self.lbl_title = Gtk.Label(label="No track playing")
        self.lbl_title.set_name("track-title")
        self.lbl_title.set_xalign(0)
        self.lbl_title.set_ellipsize(3)
        self.lbl_title.set_max_width_chars(28)
        meta_box.pack_start(self.lbl_title, False, False, 0)

        self.lbl_artist = Gtk.Label(label="")
        self.lbl_artist.set_name("track-artist")
        self.lbl_artist.set_xalign(0)
        self.lbl_artist.set_ellipsize(3)
        self.lbl_artist.set_max_width_chars(32)
        meta_box.pack_start(self.lbl_artist, False, False, 0)

        self.lbl_album = Gtk.Label(label="")
        self.lbl_album.set_name("track-album")
        self.lbl_album.set_xalign(0)
        self.lbl_album.set_ellipsize(3)
        self.lbl_album.set_max_width_chars(32)
        meta_box.pack_start(self.lbl_album, False, False, 0)

        # Progress bar
        self.progress = Gtk.ProgressBar()
        self.progress.set_name("track-progress")
        self.progress.set_fraction(0.0)
        details_box.pack_start(self.progress, False, False, 0)

        # Timestamps and source
        time_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.lbl_pos = Gtk.Label(label="00:00")
        self.lbl_pos.set_name("track-time")
        self.lbl_source = Gtk.Label(label="")
        self.lbl_source.set_name("track-source")
        self.lbl_len = Gtk.Label(label="00:00")
        self.lbl_len.set_name("track-time")
        time_box.pack_start(self.lbl_pos, False, False, 0)
        time_box.set_center_widget(self.lbl_source)
        time_box.pack_end(self.lbl_len, False, False, 0)
        details_box.pack_start(time_box, False, False, 0)

        # Controls
        ctrl_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        ctrl_box.set_name("controls-row")
        details_box.pack_start(ctrl_box, False, False, 0)

        self.btn_prev = Gtk.Button(label="󰒮 Prev")
        self.btn_prev.set_name("ctrl-btn")
        self.btn_prev.connect("clicked", self.on_prev)
        ctrl_box.pack_start(self.btn_prev, True, True, 0)

        self.btn_play = Gtk.Button(label="󰐊 Play")
        self.btn_play.set_name("ctrl-btn-play")
        self.btn_play.connect("clicked", self.on_play_pause)
        ctrl_box.pack_start(self.btn_play, True, True, 0)

        self.btn_next = Gtk.Button(label="Next 󰒭")
        self.btn_next.set_name("ctrl-btn")
        self.btn_next.connect("clicked", self.on_next)
        ctrl_box.pack_start(self.btn_next, True, True, 0)

        self.btn_transfer = Gtk.Button(label="󰓃 Here")
        self.btn_transfer.set_name("ctrl-btn")
        self.btn_transfer.set_tooltip_text("Transfer Spotify playback to this laptop")
        self.btn_transfer.set_no_show_all(True)
        self.btn_transfer.connect("clicked", self.on_transfer)
        ctrl_box.pack_start(self.btn_transfer, False, False, 0)

    def load_styles(self):
        css_provider = Gtk.CssProvider()
        colors_css = Path.home() / ".config" / "waybar" / "colors.css"
        import_rule = f"@import url('{colors_css}');" if colors_css.exists() else ""

        custom_css = f"""
        {import_rule}
        * {{
            font-family: "JetBrainsMono Nerd Font", monospace;
            font-size: 11px;
            font-weight: 500;
        }}
        #media-popup-backdrop {{
            background-color: transparent;
            background: transparent;
            border: none;
        }}
        #popup-container {{
            background-color: @surface;
            border: 1px solid @outline_variant;
            padding: 0px;
        }}
        #album-art-frame {{
            border-right: 1px solid @outline_variant;
            border-top: none;
            border-bottom: none;
            border-left: none;
            background-color: @surface_container_lowest;
            min-width: 96px;
            min-height: 96px;
        }}
        #album-art {{
            border: none;
            background-color: transparent;
        }}
        #details-box {{
            padding: 4px 10px 4px 10px;
        }}
        #track-title {{
            color: @on_surface;
            font-size: 12px;
            font-weight: 700;
        }}
        #track-artist {{
            color: @primary;
            font-size: 11px;
            font-weight: 600;
        }}
        #track-album {{
            color: @on_surface_variant;
            font-size: 10px;
        }}
        #track-progress trough {{
            background-color: @surface_container;
            border: 1px solid @outline_variant;
            min-height: 3px;
            border-radius: 0px;
        }}
        #track-progress progress {{
            background-color: @primary;
            border-radius: 0px;
        }}
        #track-time {{
            color: @outline;
            font-size: 9px;
            font-family: "JetBrainsMono Nerd Font", monospace;
        }}
        #track-source {{
            color: @on_surface_variant;
            font-size: 9px;
            font-weight: 600;
        }}
        #ctrl-btn, #ctrl-btn-play {{
            background-color: @surface_container_low;
            color: @on_surface;
            border: 1px solid @outline_variant;
            border-radius: 0px;
            min-height: 0px;
            padding: 1px 6px;
            font-size: 10px;
            font-weight: 600;
            transition: none;
        }}
        #ctrl-btn:hover {{
            background-color: @surface_container;
            color: @primary;
            border-color: @primary;
        }}
        #ctrl-btn-play {{
            background-color: @surface_container_low;
            color: @primary;
            border: 1px solid @primary;
            font-weight: 700;
        }}
        #ctrl-btn-play:hover {{
            background-color: @surface_container;
            color: @primary;
            border-color: @primary;
        }}
        """
        css_provider.load_from_data(custom_css.encode("utf-8"))
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            css_provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

    def set_placeholder_art(self):
        pixbuf = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 96, 96)
        pixbuf.fill(0x1A1B21FF)
        self.img_art.set_from_pixbuf(pixbuf)

    def _fetch_meta_async(self, uri):
        def worker():
            sh.fetch_track_metadata(uri)
            self.fetching_uri = None
            GLib.idle_add(self._refresh_once)

        self.fetching_uri = uri
        threading.Thread(target=worker, daemon=True).start()

    def _fetch_art_async(self, url):
        def worker():
            try:
                if url.startswith("file://"):
                    local_path = Path(urllib.parse.unquote(urllib.parse.urlparse(url).path))
                else:
                    art_hash = hashlib.md5(url.encode("utf-8")).hexdigest()
                    local_path = CACHE_DIR / f"{art_hash}.jpg"
                    if not local_path.exists():
                        urllib.request.urlretrieve(url, str(local_path))
                pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(
                    str(local_path), 96, 96, False
                )
                GLib.idle_add(self.img_art.set_from_pixbuf, pixbuf)
            except Exception:
                GLib.idle_add(self.set_placeholder_art)

        threading.Thread(target=worker, daemon=True).start()

    def update_info(self):
        if self.is_closing:
            return False

        state = sh.get_state(fetch_remote_meta=False)
        if not state.get("running"):
            self.smooth_close()
            return False

        status = state.get("status", "stopped")
        backend = state.get("backend", "soloist")
        dev = state.get("device_name", "NixOS")
        uri = state.get("uri", "")

        if status not in ("playing", "paused") or not uri:
            idle_title = "Plexamp Idle" if backend == "plexamp" else "Soloist Idle"
            idle_sub = "Nothing playing" if backend == "plexamp" else f"Not playing — connect to '{dev}'"
            self.lbl_title.set_text(idle_title)
            self.lbl_artist.set_text(idle_sub)
            self.lbl_album.set_text("")
            self.lbl_source.set_text("")
            self.btn_play.set_label("󰐊 Play")
            self.btn_transfer.set_visible(False)
            self.progress.set_fraction(0.0)
            self.lbl_pos.set_text("00:00")
            self.lbl_len.set_text("00:00")
            if self.current_art_url is not None:
                self.current_art_url = None
                self.set_placeholder_art()
            return True

        # Fetch remote metadata asynchronously
        if backend == "soloist" and not state.get("title") and self.fetching_uri != uri:
            self._fetch_meta_async(uri)

        is_active = state.get("is_active", False)
        title = state.get("title") or state.get("context") or "Loading..."
        artist = state.get("artist") or ""
        album = state.get("album") or state.get("context") or ""
        art_url = state.get("art_url") or ""

        self.lbl_title.set_text(title)
        self.lbl_artist.set_text(artist)
        self.lbl_album.set_text(album)
        if backend == "plexamp":
            self.lbl_source.set_text(" Plexamp")
            self.btn_transfer.set_visible(False)
        else:
            self.lbl_source.set_text(f" {dev}" if is_active else " Remote")
            self.btn_transfer.set_visible(not is_active)

        self.btn_play.set_label("󰏤 Pause" if status == "playing" else "󰐊 Play")

        pos_sec = state.get("position_sec", 0.0)
        len_sec = state.get("duration_sec", 0.0)
        if len_sec > 0:
            frac = min(1.0, max(0.0, pos_sec / len_sec))
            self.progress.set_fraction(frac)
            self.lbl_pos.set_text(f"{int(pos_sec // 60):02d}:{int(pos_sec % 60):02d}")
            self.lbl_len.set_text(f"{int(len_sec // 60):02d}:{int(len_sec % 60):02d}")
        else:
            self.progress.set_fraction(0.0)
            self.lbl_pos.set_text("00:00")
            self.lbl_len.set_text("00:00")

        if art_url and art_url != self.current_art_url:
            self.current_art_url = art_url
            self._fetch_art_async(art_url)

        return True

    def start_dismiss_timer(self, seconds=3.0):
        self.cancel_dismiss_timer()
        self.dismiss_timer_id = GLib.timeout_add(
            int(seconds * 1000), self.on_dismiss_timeout
        )

    def cancel_dismiss_timer(self):
        if self.dismiss_timer_id is not None:
            GLib.source_remove(self.dismiss_timer_id)
            self.dismiss_timer_id = None

    def on_dismiss_timeout(self):
        self.dismiss_timer_id = None
        if self.is_hovered:
            return False
        self.smooth_close()
        return False

    def on_enter_notify(self, widget, event):
        if event.detail != Gdk.NotifyType.INFERIOR:
            self.is_hovered = True
            self.cancel_dismiss_timer()
        return False

    def on_leave_notify(self, widget, event):
        if event.detail != Gdk.NotifyType.INFERIOR:
            self.is_hovered = False
            self.start_dismiss_timer(3.0)
        return False

    def smooth_close(self):
        if self.is_closing:
            return False
        self.is_closing = True
        self.cancel_dismiss_timer()
        for b in self.backdrops:
            try:
                b.destroy()
            except Exception:
                pass
        self.backdrops.clear()
        self.hide()
        self.cleanup_and_quit()
        return False

    def cleanup_and_quit(self):
        PID_FILE.unlink(missing_ok=True)
        Gtk.main_quit()
        return False

    def _refresh_once(self):
        self.update_info()
        return False

    def _send_action(self, action):
        def worker():
            sh.control(action)
            GLib.timeout_add(200, self._refresh_once)

        threading.Thread(target=worker, daemon=True).start()

    def on_prev(self, btn):
        self._send_action("prev")

    def on_play_pause(self, btn):
        self._send_action("play-pause")

    def on_next(self, btn):
        self._send_action("next")

    def on_transfer(self, btn):
        self._send_action("activate")

    def on_key_press(self, widget, event):
        if event.keyval == Gdk.KEY_Escape:
            self.smooth_close()
            return True
        return False

    def on_destroy(self, widget):
        self.cancel_dismiss_timer()
        for b in self.backdrops:
            try:
                b.destroy()
            except Exception:
                pass
        self.backdrops.clear()
        PID_FILE.unlink(missing_ok=True)
        Gtk.main_quit()


if __name__ == "__main__":
    popup = None

    def on_outside_click():
        if popup:
            popup.smooth_close()

    display = Gdk.Display.get_default()
    backdrops = []
    n_monitors = display.get_n_monitors() if display else 0
    if n_monitors > 0:
        for i in range(n_monitors):
            m = display.get_monitor(i)
            b = BackdropWindow(m, on_outside_click)
            b.show_all()
            backdrops.append(b)
    else:
        b = BackdropWindow(None, on_outside_click)
        b.show_all()
        backdrops.append(b)

    popup = MediaPopup(backdrops)
    popup.show_all()
    Gtk.main()
