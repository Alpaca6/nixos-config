{ pkgs, ... }:

{
  xdg.configFile."waybar/config.jsonc".source = ./files/waybar/config.jsonc;
  xdg.configFile."waybar/style.css".source = ./files/waybar/style.css;
  xdg.configFile."waybar/scripts/soloist_helper.py".source = ./files/waybar/soloist_helper.py;
  xdg.configFile."waybar/scripts/media-player-popup.py" = {
    source = ./files/waybar/media-player-popup.py;
    executable = true;
  };
  xdg.configFile."waybar/scripts/soloist-status.py" = {
    source = ./files/waybar/soloist-status.py;
    executable = true;
  };

  # Run Waybar as a supervised systemd user service so it auto-restarts
  # if PipeWire/portals restart during `update` / `apply`
  systemd.user.services.waybar = {
    Unit = {
      Description = "Waybar status bar for Sway";
      PartOf = [ "sway-session.target" ];
      After = [ "sway-session.target" ];
      X-Restart-Triggers = [
        "${./files/waybar/config.jsonc}"
        "${./files/waybar/style.css}"
      ];
    };
    Service = {
      ExecStart = "${pkgs.waybar}/bin/waybar";
      ExecReload = "${pkgs.coreutils}/bin/kill -SIGUSR2 $MAINPID";
      Restart = "on-failure";
      RestartSec = 1;
    };
    Install.WantedBy = [ "sway-session.target" ];
  };
}
