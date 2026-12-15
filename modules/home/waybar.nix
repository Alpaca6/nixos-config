{ ... }:

{
  xdg.configFile."waybar/config.jsonc".source = ./files/waybar/config.jsonc;
  xdg.configFile."waybar/style.css".source = ./files/waybar/style.css;
  xdg.configFile."waybar/scripts/media-player-popup.py" = {
    source = ./files/waybar/media-player-popup.py;
    executable = true;
  };
}
