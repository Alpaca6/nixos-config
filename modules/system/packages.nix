{ lib, pkgs, ... }:

let
  pythonWithGtk = pkgs.python3.withPackages (ps: [
    ps.pygobject3
    ps.pycairo
  ]);
in
{
  environment.systemPackages =
    (with pkgs; [
      # Desktop applications
      foot
      firefox
      intellij-idea
      rofimoji
      wireshark
      chromium
      nzbget
      spek

      # Desktop utilities & theming
      matugen
      ncpamixer
      networkmanagerapplet
      nwg-look
      nwg-displays
      udiskie
      xsettingsd
      polkit_gnome
      xdg-utils
      glib
      gsettings-desktop-schemas
      qt6.qtwayland
      phinger-cursors
      kora-icon-theme
      gnome-themes-extra
      adwaita-icon-theme

      # Nix & dev tools
      nvd
      nix-output-monitor
      nixfmt
      git
      gh
      nmap

      # CLI & TUI tools
      fastfetch
      btop
      htop
      eza
      ripgrep
      fd
      tealdeer
      oh-my-posh
      jq
      tree
      file
      wget
      unzip
      zip
      p7zip
      rsync
      util-linux
      dnsutils
      pciutils
      usbutils
      lsof
      soloist
      gocryptfs
      opencode
      antigravity-cli
      # Python + GTK3 LayerShell
      pythonWithGtk
      gtk3
      gtk-layer-shell
      gdk-pixbuf
      pango.out
      glib.out
      gobject-introspection
      atk
      harfbuzz
    ])
    ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
      pkgs.plexamp
    ];
}
