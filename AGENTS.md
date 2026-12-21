# Agent Context — NixOS Config (`~/nixos`)

Keep responses concise, use clickable `file://` links for referenced files, and keep comments brief and general-purpose (no troubleshooting history or banner headers).

## System & Targets
- **Flake repo:** `/home/milan/nixos` (`main`, remote `origin = https://github.com/Alpaca6/nixos-config.git`).
- **Targets in `flake.nix`:**
  - `#nixos` — `x86_64-linux` ThinkPad (Ryzen 3 5300U, integrated AMD Vega, `eDP-1` 1920x1080@60Hz + external Samsung ultrawide `DP-1`/`HDMI-A-1` 3440x1440@60Hz over USB-C).
  - `#nixos-arm` — `aarch64-linux` (Apple Silicon VM; guards 32-bit graphics/ALSA and disables x86 CPU microcode).
- **Stack:** NixOS `nixos-unstable`, Home Manager (as a NixOS module), **Sway** + **Ly TUI**, **Foot** terminal, **Waybar**, **Rofi** (`rofi-calc`, `rofimoji`), **Mako**, **Satty**, **Zsh** (Oh-My-Zsh + Oh-My-Posh), **Neovim** (`vi`/`vim` aliased to `nvim`, config at `modules/home/files/vimrc` → `~/.config/nvim/init.vim`), **PipeWire/WirePlumber**, **Chrony NTS**, **Tailscale** (manual start via `ts-on`/`ts-off`), **CUPS + Avahi**.

## Aesthetic & Preferences
- **Strict `0px` TUI aesthetic:** Sharp corners everywhere, `1px` borders, zero rounded corners, zero heavy background daemons, low RAM usage.
- **Font:** `JetBrainsMono Nerd Font` everywhere (monospaced GTK/Waybar/Rofi/Foot/Mako/Sway).
- **Cursor:** `phinger-cursors-dark` (size 24).
- **Dynamic theming:** Everything should stay synced with **Matugen** (`modules/home/files/matugen/`). Generated color files live writable in `~/.config/` (never symlinked to `/nix/store/`).
- **Fastfetch logo:** Uses full-cell Powerline triangles (`   `) in `modules/home/files/nixos-logo.txt` with ANSI `blue`/`cyan` mapped to live Matugen `primary`/`on_surface` colors.
- **Avoid:** KDE/Breeze packages, GNOME desktop bloat (GTK toolkit for apps like Firefox/Waybar/Blueman is fine), and Portal/Aperture themes.
- **Known choices:** Keep `blueman-manager` for Bluetooth (reliable pairing), `ncpamixer` for audio, `nmtui` with `~/.config/newt/palette` (dynamic Matugen tones), and `foot` (replaced `kitty`).

## Repo Map
- `flake.nix` / `flake.lock` — Flake entry point (`#nixos`, `#nixos-arm`).
- `hosts/thinkpad/` — Host config (`default.nix`, `hardware-configuration.nix`).
- `modules/system/` — `nix.nix`, `hardware.nix`, `desktop.nix`, `networking.nix`, `packages.nix`.
- `modules/home/` — `shell.nix`, `sway.nix`, `waybar.nix`, `apps.nix`, `theming.nix`, `services.nix`, raw configs/scripts in `files/`.
- `assets/wallpapers/` — Declarative wallpapers symlinked into `~/Pictures/wallpapers/`.

## Workflow & Gotchas
- **Declarative first:** Never tell the user to edit `~/.config/*` directly (they are `/nix/store/` symlinks, except Matugen's generated color files). Always edit in `~/nixos` and have the user run `apply` (`nh os switch ~/nixos`).
- **No passwordless `sudo`:** Verify with unprivileged commands (`nixfmt --check`, `nix eval`, `bash -n`, `jq empty`, `sway -C`, `foot --check-config`), then give the user `apply` (or `nh os switch ~/nixos -H nixos-arm` on ARM).
- **New files in flakes:** Run `git add -N <file>` before `nix eval` so Nix sees untracked files.
- **Do not touch/delete:** `/etc/nixos/configuration.nix` or secrets (`~/.config/soloist/env`, `~/.ssh/*`). Never commit `*.swp`, secrets, or VM `hardware-configuration.nix` over the ThinkPad's. Never run `git push` unless explicitly asked.
- **NixOS wrapped binaries:** `waybar`, `swaybg`, `swaylock`, etc. run as `.<name>-wrapped` in `/proc/<pid>/comm`; target both wrapped and unwrapped names with `pkill`/`pgrep`.
- **Symlinked scripts/wallpapers:** Use `find -L` for `~/Pictures/wallpapers/`, and use `Path(__file__).parent` (not `.resolve().parent`) in Python Waybar scripts.
- **Avoid hardcoded `/nix/store/` paths in mutable caches:** Use `--strict` for `oh-my-posh init`, and `/run/current-system/sw/bin/gh` in `~/.gitconfig`.
- **Waybar:** Runs as supervised `waybar.service` bound to `sway-session.target`. Desktop selection box runs as `desktop-marquee.service` (`modules/home/files/desktop-marquee.c`).
- **Fresh VM/machine bootstrap:** Copy `/etc/nixos/hardware-configuration.nix` *after* cloning/pulling, use `nixos-rebuild boot` (not `switch`, so Ly doesn't hijack `tty1`), and pass `--option extra-experimental-features "nix-command flakes"`.
- **Verify both targets:** When modifying shared system/home modules, validate both `#nixos` and `#nixos-arm` with `nix eval`.
