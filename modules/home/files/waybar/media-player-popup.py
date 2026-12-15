#!/usr/bin/env python3
import os
import sys
import signal
import subprocess
import urllib.request
import hashlib
import cairo
from pathlib import Path

def is_soloist_active():
    return subprocess.run(
        ["systemctl", "--user", "is-active", "--quiet", "soloist.service"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    ).returncode == 0

# Single-instance toggle mechanism
PID_FILE = Path("/tmp/waybar-media-popup.pid")
if PID_FILE.exists():
    try:
        old_pid = int(PID_FILE.read_text().strip())
        if old_pid != os.getpid():
            os.kill(old_pid, signal.SIGUSR1)  # Trigger smooth slide-out animation
            sys.exit(0)
    except ProcessLookupError:
        PID_FILE.unlink(missing_ok=True)
    except Exception:
        PID_FILE.unlink(missing_ok=True)

if not is_soloist_active():
    sys.exit(0)

PID_FILE.write_text(str(os.getpid()))

import gi
gi.require_version('Gtk', '3.0')
gi.require_version('GtkLayerShell', '0.1')
from gi.repository import Gtk, Gdk, GdkPixbuf, GLib, GtkLayerShell

CACHE_DIR = Path.home() / ".cache" / "waybar" / "album_art"
CACHE_DIR.mkdir(parents=True, exist_ok=True)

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

def run_cmd(cmd):
    try:
        return subprocess.check_output(cmd, shell=True, text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""

class BackdropWindow(Gtk.Window):
    """Transparent fullscreen layer surface to immediately detect clicks outside the popup."""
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

        # LayerShell setup (Overlay layer ensures it sits above the backdrop)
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

        # Track hover, dismissal timer, and closing state
        self.is_hovered = False
        self.dismiss_timer_id = None
        self.is_closing = False

        # Add event masks for mouse entering and leaving window
        self.add_events(
            Gdk.EventMask.ENTER_NOTIFY_MASK |
            Gdk.EventMask.LEAVE_NOTIFY_MASK |
            Gdk.EventMask.POINTER_MOTION_MASK
        )

        self.connect("destroy", self.on_destroy)
        self.connect("key-press-event", self.on_key_press)
        self.connect("enter-notify-event", self.on_enter_notify)
        self.connect("leave-notify-event", self.on_leave_notify)

        # Register signals for smooth close on toggle or SIGTERM
        signal.signal(signal.SIGUSR1, lambda s, f: GLib.idle_add(self.smooth_close))
        signal.signal(signal.SIGTERM, lambda s, f: GLib.idle_add(self.smooth_close))

        self.current_art_url = None
        self.current_art_path = None

        # Build UI
        self.setup_ui()
        self.load_styles()

        # Initial data update
        self.update_info()

        # Start initial 3-second grace timer to let user move cursor into widget
        self.start_dismiss_timer(3.0)

        # Update every second
        GLib.timeout_add(1000, self.update_info)

    def setup_ui(self):
        main_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        main_box.set_name("popup-container")
        self.add(main_box)

        # Left: Album Art Frame (Flush to outer borders on left, top, and bottom)
        self.art_frame = Gtk.Box()
        self.art_frame.set_name("album-art-frame")
        self.art_frame.set_size_request(96, 96)

        self.img_art = Gtk.Image()
        self.img_art.set_name("album-art")
        self.art_frame.pack_start(self.img_art, True, True, 0)
        self.set_placeholder_art()
        main_box.pack_start(self.art_frame, False, False, 0)

        # Right: Details & Controls
        details_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        details_box.set_name("details-box")
        main_box.pack_start(details_box, True, True, 0)

        # Metadata box (compact spacing between title, artist, album)
        meta_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        meta_box.set_name("meta-box")
        details_box.pack_start(meta_box, False, False, 0)

        self.lbl_title = Gtk.Label(label="No track playing")
        self.lbl_title.set_name("track-title")
        self.lbl_title.set_xalign(0)
        self.lbl_title.set_ellipsize(3) # END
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

        # Time indicators
        time_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.lbl_pos = Gtk.Label(label="00:00")
        self.lbl_pos.set_name("track-time")
        self.lbl_len = Gtk.Label(label="00:00")
        self.lbl_len.set_name("track-time")
        time_box.pack_start(self.lbl_pos, False, False, 0)
        time_box.pack_end(self.lbl_len, False, False, 0)
        details_box.pack_start(time_box, False, False, 0)

        # Buttons Row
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
            padding: 1px 10px 1px 10px;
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
            border-radius: 0px;
            min-height: 0px;
            padding: 1px 6px;
            font-size: 10px;
            font-weight: 700;
            transition: none;
        }}
        #ctrl-btn-play:hover {{
            background-color: @surface_container;
            color: @primary;
            border-color: @primary;
        }}
        """
        css_provider.load_from_data(custom_css.encode('utf-8'))
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            css_provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def set_placeholder_art(self):
        pixbuf = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 96, 96)
        pixbuf.fill(0x1a1b21ff)
        self.img_art.set_from_pixbuf(pixbuf)

    def update_info(self):
        if self.is_closing:
            return False

        if not is_soloist_active():
            self.smooth_close()
            return False

        status = run_cmd("playerctl -p soloist status 2>/dev/null")
        if not status or status.lower() == "stopped":
            self.lbl_title.set_text("Soloist Idle")
            self.lbl_artist.set_text(f"Not playing — connect to '{get_device_name()}'")
            self.lbl_album.set_text("")
            self.btn_play.set_label("󰐊 Play")
            self.progress.set_fraction(0.0)
            self.lbl_pos.set_text("00:00")
            self.lbl_len.set_text("00:00")
            if self.current_art_url is not None:
                self.current_art_url = None
                self.set_placeholder_art()
            return True

        title = run_cmd("playerctl -p soloist metadata xesam:title 2>/dev/null") or "Unknown Title"
        artist = run_cmd("playerctl -p soloist metadata xesam:artist 2>/dev/null") or "Unknown Artist"
        album = run_cmd("playerctl -p soloist metadata xesam:album 2>/dev/null") or ""
        art_url = run_cmd("playerctl -p soloist metadata mpris:artUrl 2>/dev/null")
        
        pos_raw = run_cmd("playerctl -p soloist position 2>/dev/null")
        len_raw = run_cmd("playerctl -p soloist metadata mpris:length 2>/dev/null")

        self.lbl_title.set_text(title)
        self.lbl_artist.set_text(artist)
        self.lbl_album.set_text(album)

        if status.lower() == "playing":
            self.btn_play.set_label("󰏤 Pause")
        else:
            self.btn_play.set_label("󰐊 Play")

        pos_sec = 0.0
        len_sec = 0.0
        try:
            if pos_raw: pos_sec = float(pos_raw)
            if len_raw: len_sec = float(len_raw) / 1000000.0
        except ValueError:
            pass

        if len_sec > 0:
            frac = min(1.0, max(0.0, pos_sec / len_sec))
            self.progress.set_fraction(frac)
            self.lbl_pos.set_text(f"{int(pos_sec//60):02d}:{int(pos_sec%60):02d}")
            self.lbl_len.set_text(f"{int(len_sec//60):02d}:{int(len_sec%60):02d}")
        else:
            self.progress.set_fraction(0.0)
            self.lbl_pos.set_text("00:00")
            self.lbl_len.set_text("00:00")

        # Update album art if changed
        if art_url and art_url != self.current_art_url:
            self.current_art_url = art_url
            self.fetch_and_set_art(art_url)

        return True

    def fetch_and_set_art(self, url):
        try:
            art_hash = hashlib.md5(url.encode('utf-8')).hexdigest()
            local_path = CACHE_DIR / f"{art_hash}.jpg"
            if not local_path.exists():
                urllib.request.urlretrieve(url, str(local_path))
            
            # Exact 96x96 square scaling without distortion or letterboxing
            pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(local_path), 96, 96, False)
            self.img_art.set_from_pixbuf(pixbuf)
        except Exception as e:
            self.set_placeholder_art()

    # --- Hover & Auto-Dismiss Timer Logic ---
    def start_dismiss_timer(self, seconds=3.0):
        self.cancel_dismiss_timer()
        self.dismiss_timer_id = GLib.timeout_add(int(seconds * 1000), self.on_dismiss_timeout)

    def cancel_dismiss_timer(self):
        if self.dismiss_timer_id is not None:
            GLib.source_remove(self.dismiss_timer_id)
            self.dismiss_timer_id = None

    def on_dismiss_timeout(self):
        self.dismiss_timer_id = None
        if self.is_hovered:
            return False  # Stay open while hovered
        self.smooth_close()
        return False

    def on_enter_notify(self, widget, event):
        # Ignore crossings to/from child widgets inside the popup
        if event.detail != Gdk.NotifyType.INFERIOR:
            self.is_hovered = True
            self.cancel_dismiss_timer()
        return False

    def on_leave_notify(self, widget, event):
        # Ignore crossings between child widgets inside the popup
        if event.detail != Gdk.NotifyType.INFERIOR:
            self.is_hovered = False
            self.start_dismiss_timer(3.0)
        return False

    def smooth_close(self):
        if self.is_closing:
            return False
        self.is_closing = True
        self.cancel_dismiss_timer()
        # Immediately destroy the transparent click catcher backdrops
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

    def on_prev(self, btn):
        run_cmd("playerctl -p soloist previous")
        GLib.timeout_add(150, self._refresh_once)

    def on_play_pause(self, btn):
        run_cmd("playerctl -p soloist play-pause")
        GLib.timeout_add(150, self._refresh_once)

    def on_next(self, btn):
        run_cmd("playerctl -p soloist next")
        GLib.timeout_add(150, self._refresh_once)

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
