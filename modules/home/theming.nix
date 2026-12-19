{
  config,
  lib,
  pkgs,
  ...
}:

{
  # Cursor theme
  home.pointerCursor = {
    enable = true;
    name = "phinger-cursors-dark";
    package = pkgs.phinger-cursors;
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  # GTK
  gtk = {
    enable = true;
    theme = {
      name = "Adwaita";
      package = pkgs.gnome-themes-extra;
    };
    iconTheme = {
      name = "kora";
      package = pkgs.kora-icon-theme;
    };
    font = {
      name = "JetBrainsMono Nerd Font";
      size = 10;
    };
    gtk2.extraConfig = ''
      gtk-toolbar-style=GTK_TOOLBAR_ICONS
      gtk-toolbar-icon-size=GTK_ICON_SIZE_LARGE_TOOLBAR
      gtk-button-images=0
      gtk-menu-images=0
      gtk-enable-event-sounds=1
      gtk-enable-input-feedback-sounds=0
      gtk-xft-antialias=1
      gtk-xft-hinting=1
      gtk-xft-hintstyle="hintslight"
      gtk-xft-rgba="none"
    '';
    gtk3 = {
      extraConfig = {
        gtk-application-prefer-dark-theme = 1;
        gtk-toolbar-style = "GTK_TOOLBAR_ICONS";
        gtk-toolbar-icon-size = "GTK_ICON_SIZE_LARGE_TOOLBAR";
        gtk-button-images = 0;
        gtk-menu-images = 0;
        gtk-enable-event-sounds = 1;
        gtk-enable-input-feedback-sounds = 0;
        gtk-xft-antialias = 1;
        gtk-xft-hinting = 1;
        gtk-xft-hintstyle = "hintslight";
        gtk-xft-rgba = "none";
      };
      extraCss = ''
        @import 'colors.css';

        window, .window-frame, decoration, popover, menu, tooltip {
            border-radius: 0px;
        }
      '';
    };
    gtk4 = {
      extraConfig = {
        gtk-application-prefer-dark-theme = 1;
        gtk-xft-antialias = 1;
        gtk-xft-hinting = 1;
        gtk-xft-hintstyle = "hintslight";
        gtk-xft-rgba = "none";
      };
      extraCss = ''
        @import 'colors.css';

        window, .window-frame, decoration, popover, menu, tooltip {
            border-radius: 0px;
        }
      '';
    };
  };

  # Qt6ct
  xdg.configFile."qt6ct/qt6ct.conf".text = ''
    [Appearance]
    color_scheme_path=/run/current-system/sw/share/qt6ct/colors/darker.conf
    custom_palette=true
    icon_theme=kora
    standard_dialogs=default
    style=Fusion

    [Interface]
    activate_item_on_single_click=1
    buttonbox_layout=0
    cursor_flash_time=1000
    dialog_buttons_have_icons=1
    double_click_interval=400
    gui_effects=@Invalid()
    keyboard_scheme=2
    menus_have_icons=true
    show_shortcuts_in_context_menus=true
    stylesheets=@Invalid()
    toolbutton_style=4
    underline_shortcut=1
    wheel_scroll_lines=3

    [Troubleshooting]
    force_raster_widgets=1
    ignored_applications=@Invalid()
  '';

  # XSettingsd & fontconfig
  xdg.configFile."xsettingsd/xsettingsd.conf".text = ''
    Net/ThemeName "Adwaita"
    Net/IconThemeName "kora"
    Gtk/CursorThemeName "phinger-cursors-dark"
    Net/EnableEventSounds 1
    EnableInputFeedbackSounds 0
    Xft/Antialias 1
    Xft/Hinting 1
    Xft/HintStyle "hintslight"
    Xft/RGBA "none"
  '';

  xdg.configFile."fontconfig/fonts.conf".source = ./files/fonts.conf;

  # Newt / nmtui palette
  xdg.configFile."newt/palette".text = ''
    root=white,default
    border=blue,default
    window=white,default
    shadow=default,default
    title=blue,default
    button=black,blue
    actbutton=black,blue
    compactbutton=white,default
    checkbox=white,default
    actcheckbox=black,blue
    entry=white,black
    disentry=black,default
    label=white,default
    listbox=white,default
    actlistbox=black,blue
    sellistbox=blue,default
    actsellistbox=black,blue
    textbox=white,default
    acttextbox=black,blue
    emptyscale=white,black
    fullscale=black,blue
    helpline=blue,default
    roottext=white,default
  '';

  # Matugen
  xdg.configFile."matugen/config.toml".source = ./files/matugen/config.toml;
  xdg.configFile."matugen/templates" = {
    source = ./files/matugen/templates;
    recursive = true;
  };
  xdg.configFile."matugen/post-hook-scripts/gtk-themes-reload.sh" = {
    source = ./files/matugen/post-hook-scripts/gtk-themes-reload.sh;
    executable = true;
  };

  # Wallpapers
  home.file."Pictures/wallpapers" = {
    source = ../../assets/wallpapers;
    recursive = true;
  };

  # Generate initial Matugen theme if missing
  home.activation.initMatugen = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.cache/sway" "$HOME/.config/sway" "$HOME/.config/swaylock" \
      "$HOME/.config/mako" "$HOME/.config/waybar" "$HOME/.config/rofi" \
      "$HOME/.config/foot" "$HOME/.config/btop/themes" \
      "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0"

    DEFAULT_WP="$HOME/Pictures/wallpapers/amazing-nature-mountain.jpg"
    CACHE_FILE="$HOME/.cache/sway/current_wallpaper"

    if [ ! -f "$CACHE_FILE" ] || [ ! -f "$(cat "$CACHE_FILE" 2>/dev/null || true)" ]; then
      echo "$DEFAULT_WP" > "$CACHE_FILE"
    fi

    if [ ! -f "$HOME/.config/sway/colors" ] || [ ! -f "$HOME/.config/waybar/colors.css" ] || [ ! -f "$HOME/.config/mako/config" ] || [ ! -f "$HOME/.config/foot/colors-matugen.ini" ]; then
      WP="$(cat "$CACHE_FILE")"
      if [ -f "$WP" ]; then
        ${pkgs.matugen}/bin/matugen image "$WP" --source-color-index 0 -m dark >/dev/null 2>&1 || true
      fi
    fi
  '';
}
