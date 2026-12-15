{ ... }:

{
  # Low-battery monitor (oneshot timer, zero idle RAM)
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

  # Soloist headless Spotify Connect + MPRIS user services (manual start via Rofi)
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
      ExecStart = "%h/.local/bin/soloist --device-name \${SOLOIST_DEVICE_NAME} --api-key \${SOLOIST_API_KEY} --cache-size 2048 --ws 127.0.0.1:0";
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
    };
    Service = {
      ExecStart = "%h/.local/bin/soloist-mpris";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "soloist.service" ];
  };

  systemd.user.services.soloist-update = {
    Unit = {
      Description = "Update Spotify Soloist before its build expires";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "%h/.local/bin/soloist-update";
      Nice = 10;
    };
  };

  # Rofi desktop entry for Soloist toggle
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

  # Rofi desktop entry for Satty snipping/annotation tool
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
}
