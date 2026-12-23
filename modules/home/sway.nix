{ ... }:

{
  xdg.configFile."sway/config".source = ./files/sway-config;

  xdg.configFile."sway/scripts/bt-toggle.sh" = {
    source = ./files/sway-scripts/bt-toggle.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/clamshell-inhibit.sh" = {
    source = ./files/sway-scripts/clamshell-inhibit.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/clamshell.sh" = {
    source = ./files/sway-scripts/clamshell.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/dnd-toggle.sh" = {
    source = ./files/sway-scripts/dnd-toggle.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/lock.sh" = {
    source = ./files/sway-scripts/lock.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/low-battery.sh" = {
    source = ./files/sway-scripts/low-battery.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/media-ctl.sh" = {
    source = ./files/sway-scripts/media-ctl.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/ocr.sh" = {
    source = ./files/sway-scripts/ocr.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/powermenu.sh" = {
    source = ./files/sway-scripts/powermenu.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/screenshot.sh" = {
    source = ./files/sway-scripts/screenshot.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/soloist-toggle.sh" = {
    source = ./files/sway-scripts/soloist-toggle.sh;
    executable = true;
  };
  xdg.configFile."sway/scripts/wallpaper.sh" = {
    source = ./files/sway-scripts/wallpaper.sh;
    executable = true;
  };

  xdg.configFile."environment.d/wayland.conf".text = ''
    XCURSOR_THEME=phinger-cursors-dark
    XCURSOR_SIZE=24
    FREETYPE_PROPERTIES="truetype:interpreter-version=40"
    MOZ_ENABLE_WAYLAND=1
    OZONE_PLATFORM=wayland
    ELECTRON_OZONE_PLATFORM_HINT=wayland
    QT_QPA_PLATFORM="wayland;xcb"
    QT_QPA_PLATFORMTHEME=qt6ct
    QT_WAYLAND_DISABLE_WINDOWDECORATION=1
    SDL_VIDEODRIVER=wayland
    GDK_BACKEND="wayland,x11,*"
    NO_AT_BRIDGE=1
    NEWT_COLORS_FILE=/home/milan/.config/newt/palette
    _JAVA_OPTIONS="-Dawt.useSystemAAFontSettings=on -Dswing.aatext=true"
  '';

  xdg.configFile."xdg-desktop-portal/sway-portals.conf".text = ''
    [preferred]
    default=gtk
    org.freedesktop.impl.portal.Screenshot=wlr
    org.freedesktop.impl.portal.ScreenCast=wlr
  '';
}
