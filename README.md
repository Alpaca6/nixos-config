# NixOS + Sway + Home Manager (ThinkPad)

Declarative NixOS Flake + Home Manager configuration for a ThinkPad (Ryzen 3 5300U) running **Sway** + **Ly TUI** with a strict `0px` TUI aesthetic, JetBrains Mono Nerd Font, live **Matugen** dynamic theming, custom **Waybar + Soloist** media card, **Satty** snipping tool, **Chrony NTS**, and ThinkPad hardware tweaks.

## Repository Layout

- `flake.nix` / `flake.lock` — Flake entry point pinning `nixpkgs` (`nixos-unstable`) and `home-manager`.
- `hosts/thinkpad/` — Host configuration (`default.nix`, `hardware-configuration.nix`).
- `modules/system/` — System modules:
  - `nix.nix` — Flakes, `nh` helper + weekly rollback-safe cleanup (`--keep-since 7d --keep 5`), `nix-ld`, store optimization.
  - `hardware.nix` — AMD graphics, ZRAM + VM tuning, `earlyoom`, `fwupd`, Bluetooth (`AutoEnable=false`), ThinkPad `thinkpad_acpi` fan control + `fan` CLI, battery charge thresholds (`75/80%`).
  - `desktop.nix` — Ly TUI display manager, Sway, PipeWire + WirePlumber, Polkit, Qt6 (`Fusion` + `qt6ct`), `phinger-cursors-dark`, fonts.
  - `networking.nix` — NetworkManager, firewall (OpenSSH, LocalSend, LAN-only Soloist Zeroconf), Chrony NTS, manual-start Tailscale.
  - `packages.nix` — System packages.
- `modules/home/` — Home Manager modules (`shell.nix`, `sway.nix`, `waybar.nix`, `apps.nix`, `theming.nix`, `services.nix`) + raw configs/scripts in `files/`.
- `assets/wallpapers/` — Wallpapers managed declaratively into `~/Pictures/wallpapers/`.

## Daily Workflow

| Alias | Command | Purpose |
| --- | --- | --- |
| `nixc` | `cd ~/nixos && vim .` | Browse & edit config repo (no `sudo`) |
| `nixp` | `vim ~/nixos/modules/system/packages.nix` | Add / remove packages |
| `nixs <pkg>` | `nix search nixpkgs <pkg>` | Search `nixpkgs` |
| `apply` | `nh os switch ~/nixos` | Rebuild & switch (shows package diff) |
| `apply-boot` | `nh os boot ~/nixos` | Stage generation for next boot |
| `update` | `nix flake update --flake ~/nixos && nh os switch ~/nixos` | Update `flake.lock` & apply |
| `nix-diff` | `nvd diff /run/booted-system /run/current-system` | Diff booted vs current system |
| `nix-rollback` | `sudo nixos-rebuild switch --rollback` | Roll back packages + dotfiles together |
| `nix-clean` | `nh clean all --keep-since 7d --keep 5` | Prune old generations safely |

## Keybinds Quick Reference

- `Super + Return` — Kitty terminal (`kitty -1`)
- `Super + Space` — Rofi launcher (`Soloist`, `Snip`, apps)
- `Super + Q` / `F` / `T` — Close / Fullscreen / Float
- `Super + V` — Clipboard history (`cliphist` + Rofi)
- `Super + Shift + W` / `Super + Ctrl + W` — Random / Pick wallpaper + Matugen retheme
- `Print` / `Shift + Print` / `Super + Alt + A` — Area screenshot / Satty snip & annotate / OCR
- `Super + L` / `Super + Ctrl + P` — Lock (`swaylock`) / Power menu
- `Super + Shift + R` / `Super + Shift + B` — Reload Sway / Restart Waybar

## Bootstrap on a Fresh NixOS Install

1. Clone this repository to `~/nixos`:
   ```bash
   git clone https://github.com/Alpaca6/nixos-config.git ~/nixos
   ```
2. Copy the new machine's `/etc/nixos/hardware-configuration.nix` into `~/nixos/hosts/thinkpad/hardware-configuration.nix` (or add a new host under `hosts/`).
3. Switch to the flake and reboot (use `#nixos-arm` instead of `#nixos` on ARM64 / Apple Silicon VMs):
   ```bash
   sudo nixos-rebuild switch --flake ~/nixos#nixos --option extra-experimental-features "nix-command flakes"
   sudo reboot
   ```
4. Restore excluded secrets & runtime state:
   - `~/.config/soloist/env` (`chmod 600`, containing `SOLOIST_DEVICE_NAME=NixOS` and `SOLOIST_API_KEY=...`)
   - `~/.ssh/` (if used)
   - Pair Tailscale (`ts-on && sudo tailscale up --login-server ...`) and Soloist once.
