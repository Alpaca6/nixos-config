# NixOS + Sway + Home Manager (ThinkPad)

Declarative NixOS Flake + Home Manager configuration for a ThinkPad (Ryzen 3 5300U) running **Sway** + **Ly TUI** with a strict `0px` TUI aesthetic, JetBrains Mono Nerd Font, live **Matugen** dynamic theming, custom **Waybar + Soloist** media card, **Satty** snipping tool, **Chrony NTS**, and ThinkPad hardware tweaks.

## Repository Layout

- `flake.nix` / `flake.lock` — Flake entry point pinning `nixpkgs` (`nixos-unstable`) and `home-manager`. Exposes `#nixos` (`x86_64-linux`) and `#nixos-arm` (`aarch64-linux`, e.g. Apple Silicon VMs).
- `hosts/thinkpad/` — Host configuration (`default.nix`, `hardware-configuration.nix`).
- `modules/system/` — System modules:
  - `nix.nix` — Flakes, `nh` helper + weekly rollback-safe cleanup (`--keep-since 7d --keep 5`), `nix-ld`, store optimization.
  - `hardware.nix` — AMD graphics, ZRAM + VM tuning, `earlyoom`, `fwupd`, Bluetooth (on at boot), ThinkPad `thinkpad_acpi` fan control + `fan` CLI, battery charge thresholds (`75/80%`).
  - `desktop.nix` — Ly TUI display manager, Sway, PipeWire + WirePlumber, Polkit, Qt6 (`Fusion` + `qt6ct`), `phinger-cursors-dark`, fonts.
  - `networking.nix` — NetworkManager, firewall (OpenSSH, LocalSend, LAN-only Soloist Zeroconf), Chrony NTS, manual-start Tailscale.
  - `packages.nix` — System packages.
- `modules/home/` — Home Manager modules (`shell.nix`, `sway.nix`, `waybar.nix`, `apps.nix`, `theming.nix`, `services.nix`) + raw configs/scripts in `files/`.
- `assets/wallpapers/` — Wallpapers managed declaratively into `~/Pictures/wallpapers/`.

## Daily Workflow

| Alias | Command | Purpose |
| --- | --- | --- |
| `nixc` | `cd ~/nixos && nvim .` | Browse & edit config repo (no `sudo`) |
| `nixp` | `nvim ~/nixos/modules/system/packages.nix` | Add / remove packages |
| `nixs <pkg>` | `nix search nixpkgs <pkg>` | Search `nixpkgs` |
| `apply` | `nh os switch ~/nixos` | Rebuild & switch (shows package diff) |
| `apply-boot` | `nh os boot ~/nixos` | Stage generation for next boot |
| `update` | `nix flake update --flake ~/nixos && nh os switch ~/nixos` | Update `flake.lock` & apply |
| `nix-diff` | `nvd diff /run/booted-system /run/current-system` | Diff booted vs current system |
| `nix-rollback` | `sudo nixos-rebuild switch --rollback` | Roll back packages + dotfiles together |
| `nix-clean` | `nh clean all --keep 2 && sudo /run/current-system/bin/switch-to-configuration boot` | Keep 2 generations & clean bootloader |

## Keybinds Quick Reference

- `Super + Return` — Foot terminal (`foot`)
- `Super + Space` — Rofi launcher (`Soloist`, `Snip`, apps)
- `Super + E` / `C` / `Ctrl + E` — Files (`yazi`) / Calculator (`rofi-calc`) / Emoji (`rofimoji`)
- `Super + Q` / `F` / `T` — Close / Fullscreen / Float
- `Super + Shift + T` — Switch focus between tiled & floating windows
- `Super + Arrow` — Focus window
- `Super + Alt + Arrow` — Move / swap window
- `Super + Shift + Arrow` — Resize window (`±60px`)
- `Super + J` / `G` — Toggle split orientation / Tabbed layout
- `Super + \` / `-` — Split next window horizontally / vertically
- `Super + Shift + S` / `Super + S` — Send to / Show scratchpad
- `Super + 1-0` / `Super + Shift + 1-0` — Switch / Move window to workspace
- `Super + V` — Clipboard history (`cliphist` + Rofi)
- `Super + Shift + W` / `Super + Ctrl + W` — Random / Pick wallpaper + Matugen retheme
- `Print` / `Shift + Print` / `Super + Alt + A` — Area screenshot / Satty snip & annotate / OCR
- `Super + L` / `Super + Ctrl + P` — Lock (`swaylock`) / Power menu
- `Super + Shift + R` / `Super + Shift + B` — Reload Sway / Restart Waybar
- `Super + Ctrl + B` — Turn on Bluetooth
- `Super + Ctrl + D` — Toggle laptop screen off/on (external-only mode)

## Bootstrap on a Fresh NixOS Install (Bare Metal or VM)

> **Prerequisites:** Make sure `git` is installed (on a minimal install, either add `git` to `/etc/nixos/configuration.nix` or run `nix-shell -p git`).

1. Clone this repository to `~/nixos`:
   ```bash
   git clone https://github.com/Alpaca6/nixos-config.git ~/nixos
   ```
2. **Replace `hardware-configuration.nix` with the new machine's own hardware scan** (do this *after* cloning/pulling — never boot with another machine's disk UUIDs or missing VM modules like `virtio_pci` / `qemu-guest.nix`, and don't commit a VM's hardware file back over your main host):
   ```bash
   cp /etc/nixos/hardware-configuration.nix ~/nixos/hosts/thinkpad/hardware-configuration.nix
   ```
   *(Double-check with `diff -u /etc/nixos/hardware-configuration.nix ~/nixos/hosts/thinkpad/hardware-configuration.nix` — it should output nothing.)*
3. Stage the new generation for the next boot and reboot:
   - **x86_64** (ThinkPad / PC):
     ```bash
     sudo nixos-rebuild boot --flake ~/nixos#nixos --option extra-experimental-features "nix-command flakes"
     sudo reboot
     ```
   - **ARM64** (Apple Silicon UTM / Parallels / ARM Linux):
     ```bash
     sudo nixos-rebuild boot --flake ~/nixos#nixos-arm --option extra-experimental-features "nix-command flakes"
     sudo reboot
     ```
   > **Why `boot` instead of `switch`?** On a fresh TTY-only install, **Ly** is configured to take over `tty1` (`Conflicts=autovt@tty1.service`). Running `switch` from `tty1` will clear your terminal mid-activation as soon as Ly starts; `boot` builds cleanly and boots straight into Ly → Sway.
   >
   > **Why `--option extra-experimental-features`?** Newer NixOS (`nixos-rebuild-ng`) does not accept `--extra-experimental-features` directly; pass it via `--option`. Once booted into the flake, flakes are enabled permanently.
4. **Ongoing rebuilds on ARM64:** Because `apply` (`nh os switch ~/nixos`) defaults to matching the machine's hostname (`nixos`), pass `-H nixos-arm` on ARM machines/VMs:
   ```bash
   nh os switch ~/nixos -H nixos-arm
   ```
5. Restore excluded secrets & runtime state:
   - `~/.config/soloist/env` (`chmod 600`, containing `SOLOIST_DEVICE_NAME=NixOS` and `SOLOIST_API_KEY=...`)
   - `~/.ssh/` (if used)
   - Pair Tailscale (`ts-on && sudo tailscale up --login-server ...`) and Soloist once.
