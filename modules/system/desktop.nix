{ pkgs, ... }:

{
  # Audio
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = pkgs.stdenv.hostPlatform.isx86_64;
    pulse.enable = true;
    wireplumber.enable = true;
  };

  # Display manager
  services.displayManager.ly = {
    enable = true;
    x11Support = false;
    settings = {
      animation = "none";
      asterisk = "X";
      auth_fails = 3;
      battery_id = "BAT0";
      bg = "0x00080808";
      bigclock = "en";
      bigclock_12hr = false;
      bigclock_seconds = true;
      blank_box = true;
      border_fg = "0x00FFFFFF";
      box_title = "NIXOS // SWAY";
      clear_password = true;
      clock = "%c";
      fg = "0x00FFFFFF";
      full_color = true;
      input_len = 34;
      margin_box_h = 2;
      margin_box_v = 1;
    };
  };

  # Sway
  programs.sway = {
    enable = true;
    wrapperFeatures.gtk = true;
    extraSessionCommands = ''
      export XCURSOR_THEME=phinger-cursors-dark
      export XCURSOR_SIZE=24
      export FREETYPE_PROPERTIES="truetype:interpreter-version=40"
      export MOZ_ENABLE_WAYLAND=1
      export OZONE_PLATFORM=wayland
      export ELECTRON_OZONE_PLATFORM_HINT=wayland
      export QT_QPA_PLATFORM="wayland;xcb"
      export QT_QPA_PLATFORMTHEME=qt6ct
      export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
      export SDL_VIDEODRIVER=wayland
      export GDK_BACKEND="wayland,x11,*"
      export NO_AT_BRIDGE=1
      export _JAVA_OPTIONS="-Dawt.useSystemAAFontSettings=on -Dswing.aatext=true"
    '';
    extraPackages = with pkgs; [
      swaybg
      swayidle
      swaylock
      waybar
      (rofi.override { plugins = [ rofi-calc ]; })
      mako
      cliphist
      wl-clipboard
      grim
      slurp
      satty
      brightnessctl
      playerctl
      libnotify
    ];
  };

  # Polkit authentication agent
  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    description = "polkit-gnome-authentication-agent-1";
    wantedBy = [ "graphical-session.target" ];
    wants = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
      TimeoutStopSec = 10;
    };
  };

  # Qt theming
  qt = {
    enable = true;
    platformTheme = "qt5ct";
  };

  # Expose qt6ct themes & GObject typelibs
  environment.pathsToLink = [
    "/share/qt6ct"
    "/lib/girepository-1.0"
  ];

  environment.sessionVariables = {
    GI_TYPELIB_PATH = "/run/current-system/sw/lib/girepository-1.0";
  };

  # Fonts
  fonts = {
    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      nerd-fonts.fira-code
      nerd-fonts.symbols-only
      fira-sans
      liberation_ttf
      noto-fonts
      noto-fonts-color-emoji
      font-awesome
    ];
    fontconfig = {
      enable = true;
      antialias = true;
      hinting = {
        enable = true;
        style = "slight";
      };
      subpixel.rgba = "none";
      defaultFonts = {
        monospace = [ "JetBrainsMono Nerd Font" ];
        sansSerif = [
          "Liberation Sans"
          "Noto Sans"
        ];
        serif = [
          "Liberation Serif"
          "Noto Serif"
        ];
        emoji = [ "Noto Color Emoji" ];
      };
    };
  };
}
