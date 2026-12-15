{ pkgs, ... }:

let
  thinkpad-fan = pkgs.writeShellScriptBin "thinkpad-fan" ''
    set -e

    if [ "$(cat /sys/module/thinkpad_acpi/parameters/fan_control 2>/dev/null)" != "Y" ]; then
        ${pkgs.kmod}/bin/modprobe -r thinkpad_acpi 2>/dev/null && ${pkgs.kmod}/bin/modprobe thinkpad_acpi 2>/dev/null || true
    fi

    FAN_FILE="/proc/acpi/ibm/fan"

    if [ ! -f "$FAN_FILE" ]; then
        echo "Error: $FAN_FILE does not exist. Is thinkpad_acpi loaded with fan_control=1?" >&2
        exit 1
    fi

    show_status() {
        echo "=== ThinkPad Fan Status ==="
        local status speed level temp
        status=$(grep "^status:" "$FAN_FILE" | ${pkgs.gawk}/bin/awk '{print $2}')
        speed=$(grep "^speed:" "$FAN_FILE" | ${pkgs.gawk}/bin/awk '{print $2}')
        level=$(grep "^level:" "$FAN_FILE" | ${pkgs.gawk}/bin/awk '{print $2}')

        if [ "$level" = "disengaged" ] || [ "$level" = "full-speed" ]; then
            level="max"
        elif [ "$level" = "7" ]; then
            level="7 (max)"
        fi

        echo "status:		$status"
        echo "speed:		$speed RPM"
        echo "level:		$level"
        temp=$(${pkgs.gawk}/bin/awk '{print $2}' /proc/acpi/ibm/thermal 2>/dev/null || true)
        [ -n "$temp" ] && echo "cpu_temp:	''${temp}°C"
    }

    case "''${1:-}" in
        ""|status) show_status ;;
        auto)
            echo "level auto" > "$FAN_FILE"
            echo "Fan set to: auto (automatic hardware control)"
            ;;
        full|max)
            echo "level 7" > "$FAN_FILE"
            echo "Fan set to: max (level 7)"
            ;;
        disengaged)
            (echo "level full-speed" > "$FAN_FILE" 2>/dev/null) || (echo "level 7" > "$FAN_FILE")
            echo "Fan set to: max (full speed)"
            ;;
        [0-7])
            echo "level $1" > "$FAN_FILE"
            echo "Fan set to level: $1"
            ;;
        *)
            echo "Usage: fan [0-7 | auto | max | status]"
            echo "  fan auto    - Automatic hardware control (default)"
            echo "  fan max     - Maximum speed (level 7)"
            echo "  fan 1-7     - Specific speed level (1=lowest, 7=highest)"
            echo "  fan 0       - Turn fan off"
            echo "  fan status  - Show current fan speed, level, and temp"
            exit 1
            ;;
    esac
  '';

  fan = pkgs.writeShellScriptBin "fan" ''
    if [ "''${1:-}" = "" ] || [ "''${1:-}" = "status" ]; then
        exec ${thinkpad-fan}/bin/thinkpad-fan status
    else
        exec /run/wrappers/bin/sudo ${thinkpad-fan}/bin/thinkpad-fan "$@"
    fi
  '';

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
    localsend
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

    # Modern TUI & CLI essentials
    fastfetch
    btop
    htop
    yazi
    eza
    bat
    ripgrep
    fd
    fzf
    zoxide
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

    # ThinkPad fan helper
    thinkpad-fan
    fan
  ];
}
