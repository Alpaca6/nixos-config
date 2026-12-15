{ pkgs, ... }:

let
  pythonWithGtk = pkgs.python3.withPackages (ps: [
    ps.pygobject3
    ps.pycairo
  ]);
in
{
  environment.systemPackages = with pkgs; [
    # Core desktop applications
    kitty
    firefox
    antigravity-cli
    nautilus
    gnome-calculator
    loupe
    gnome-text-editor
    emote

    # Desktop utilities & theming (zero KDE/Breeze)
    matugen
    pavucontrol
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
    bibata-cursors
    kora-icon-theme
    gnome-themes-extra
    adwaita-icon-theme

    # Nix & dev tooling
    nvd
    nix-output-monitor
    nixfmt
    git

    # Modern TUI & CLI essentials (yazi, zoxide, fzf, bat managed via Home Manager)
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
    imagemagick
    tesseract
    util-linux
    dnsutils
    pciutils
    usbutils
    lsof

    # Python + GTK3 LayerShell (for Waybar media popup)
    pythonWithGtk
    gtk3
    gtk-layer-shell
    gdk-pixbuf
    pango.out
    glib.out
    gobject-introspection
    atk
    harfbuzz
  ];
}
