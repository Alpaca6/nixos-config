{ ... }:

{
  xdg.configFile."rofi/config.rasi".source = ./files/rofi-config.rasi;
  xdg.configFile."kitty/kitty.conf".source = ./files/kitty.conf;

  xdg.configFile."chromium-flags.conf".text = ''
    --ozone-platform=wayland
    --ozone-platform-hint=wayland
    --enable-features=TouchpadOverscrollHistoryNavigation
  '';
}
