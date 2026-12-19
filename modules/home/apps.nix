{ ... }:

{
  xdg.configFile."rofi/config.rasi".source = ./files/rofi-config.rasi;
  xdg.configFile."foot/foot.ini".source = ./files/foot.ini;

  xdg.configFile."chromium-flags.conf".text = ''
    --ozone-platform=wayland
    --ozone-platform-hint=wayland
    --enable-features=TouchpadOverscrollHistoryNavigation
  '';
}
