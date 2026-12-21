{ pkgs, ... }:

let
  desktop-marquee = pkgs.stdenv.mkDerivation {
    pname = "desktop-marquee";
    version = "0.1.0";
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [
      pkgs.gtk3
      pkgs.gtk-layer-shell
    ];
    buildPhase = ''
      $CC -O2 -Wall ${./files/desktop-marquee.c} -o desktop-marquee \
        $(pkg-config --cflags --libs gtk+-3.0 gtk-layer-shell-0) -lm
    '';
    installPhase = ''
      mkdir -p $out/bin
      install -m755 desktop-marquee $out/bin/desktop-marquee
    '';
  };
in
{
  # Desktop LMB selection box
  systemd.user.services.desktop-marquee = {
    Unit = {
      Description = "Desktop selection rectangle for Sway";
      PartOf = [ "sway-session.target" ];
      After = [ "sway-session.target" ];
    };
    Service = {
      ExecStart = "${desktop-marquee}/bin/desktop-marquee";
      Restart = "on-failure";
      RestartSec = 1;
    };
    Install.WantedBy = [ "sway-session.target" ];
  };

  # Low-battery monitor
  systemd.user.services.low-battery = {
    Unit.Description = "Low-Battery Monitor";
    Service = {
      Type = "oneshot";
      ExecStart = "%h/.config/sway/scripts/low-battery.sh";
    };
  };

  systemd.user.timers.low-battery = {
    Unit.Description = "Check battery level every 2 minutes";
    Timer = {
      OnBootSec = "2min";
      OnUnitActiveSec = "2min";
      AccuracySec = "30s";
    };
    Install.WantedBy = [ "timers.target" ];
  };

  # Soloist
  systemd.user.services.soloist = {
    Unit = {
      Description = "Spotify Soloist: this computer as a Spotify Connect speaker";
      After = [
        "pipewire.service"
        "pipewire-pulse.service"
      ];
      ConditionPathExists = "%h/.config/soloist/env";
    };
    Service = {
      Environment = "SOLOIST_DEVICE_NAME=%H";
      EnvironmentFile = "%h/.config/soloist/env";
      ExecStartPre = ''/bin/sh -c 'end=$$(($$(date +%%s) + 120)); while [ "$$(date +%%s)" -lt "$$end" ]; do timeout 3 getent ahosts apresolve.spotify.com >/dev/null 2>&1 && exit 0; sleep 2; done; exit 0' '';
      TimeoutStartSec = "3min";
      ExecStart = "${pkgs.soloist}/bin/soloist --device-name \${SOLOIST_DEVICE_NAME} --api-key \${SOLOIST_API_KEY} --cache-size 2048 --ws 127.0.0.1:0";
      Restart = "on-failure";
      RestartSec = 10;
      RestartPreventExitStatus = 10;
    };
  };

  systemd.user.services.soloist-mpris = {
    Unit = {
      Description = "Spotify Soloist as an MPRIS player (bars, media keys, playerctl)";
      PartOf = [ "soloist.service" ];
      After = [ "soloist.service" ];
      ConditionPathExists = "%h/.local/bin/soloist-mpris";
    };
    Service = {
      ExecStart = "%h/.local/bin/soloist-mpris";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "soloist.service" ];
  };

  # Desktop entries
  xdg.desktopEntries.soloist = {
    name = "Soloist";
    genericName = "Spotify Connect";
    comment = "Start or stop Soloist headless Spotify Connect";
    exec = "/home/milan/.config/sway/scripts/soloist-toggle.sh";
    icon = "audio-x-generic";
    terminal = false;
    categories = [
      "AudioVideo"
      "Audio"
    ];
    settings.Keywords = "spotify;music;soloist;connect;";
  };

  xdg.desktopEntries.snip = {
    name = "Snip";
    genericName = "Screenshot & Annotation Tool";
    comment = "Select a screen region and annotate it with Satty";
    exec = "/home/milan/.config/sway/scripts/screenshot.sh --edit";
    icon = "applets-screenshooter";
    terminal = false;
    categories = [
      "Graphics"
      "Utility"
    ];
    settings.Keywords = "screenshot;snip;satty;capture;annotate;";
  };

  xdg.desktopEntries.wallpaper = {
    name = "Wallpaper";
    genericName = "Wallpaper & Theme Picker";
    comment = "Choose a wallpaper and update Matugen colors";
    exec = "/home/milan/.config/sway/scripts/wallpaper.sh --pick";
    icon = "preferences-desktop-wallpaper";
    terminal = false;
    categories = [
      "Settings"
      "DesktopSettings"
    ];
    settings.Keywords = "wallpaper;background;theme;matugen;colors;";
  };
}
