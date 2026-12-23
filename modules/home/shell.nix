{ lib, pkgs, ... }:

let
  stopwatch = pkgs.stdenv.mkDerivation {
    pname = "stopwatch";
    version = "0.1.0";
    src = ./files/stopwatch.c;
    dontUnpack = true;
    buildPhase = ''
      $CC -O2 -Wall -Wextra $src -o stopwatch
    '';
    installPhase = ''
      mkdir -p $out/bin
      install -m755 stopwatch $out/bin/stopwatch
    '';
  };
in
{
  home.packages = [ stopwatch ];

  programs.zsh = {
    enable = true;
    enableCompletion = false; # Handled by Oh-My-Zsh
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    oh-my-zsh = {
      enable = true;
      extraConfig = ''
        ZSH_DISABLE_COMPFIX=true
        DISABLE_AUTO_UPDATE=true
        DISABLE_MAGIC_FUNCTIONS=true
      '';
      plugins = [
        "git"
        "sudo"
        "web-search"
        "copyfile"
        "copybuffer"
        "dirhistory"
      ];
    };

    history = {
      size = 10000;
      save = 10000;
      path = "$HOME/.zsh_history";
      append = true;
    };

    sessionVariables = {
      EDITOR = "nvim";
      FREETYPE_PROPERTIES = "truetype:interpreter-version=40";
      NH_FLAKE = "/home/milan/nixos";
      NEWT_COLORS_FILE = "/home/milan/.config/newt/palette";
    };

    shellAliases = {
      ".." = "cd ..";
      c = "clear";
      ff = "fastfetch";
      nf = "fastfetch";
      pf = "fastfetch";
      v = "nvim";
      sw = "stopwatch";
      wifi = "nmtui";
      lock = "~/.config/sway/scripts/lock.sh";
      shutdown = "systemctl poweroff";
      wallpaper = "~/.config/sway/scripts/wallpaper.sh --pick";
      screenshot = "~/.config/sway/scripts/screenshot.sh --area";
      snip = "~/.config/sway/scripts/screenshot.sh --edit";
      ts-on = "sudo systemctl start tailscaled";
      ts-off = "sudo systemctl stop tailscaled";

      # NixOS
      nixc = "cd ~/nixos && nvim .";
      nixp = "nvim ~/nixos/modules/system/packages.nix";
      nixs = "nix search nixpkgs";
      apply = "nh os switch ~/nixos";
      apply-boot = "nh os boot ~/nixos";
      update = "nix flake update --flake ~/nixos && nh os switch ~/nixos";
      nix-diff = "nvd diff /run/booted-system /run/current-system";
      nix-rollback = "sudo nixos-rebuild switch --rollback";
      nix-clean = "nh clean all --keep 2 && sudo /run/current-system/bin/switch-to-configuration boot";

      # Git
      gs = "git status";
      ga = "git add";
      gc = "git commit -m";
      gp = "git push";
      gpl = "git pull";
      gst = "git stash";
      gsp = "git stash; git pull";
      gfo = "git fetch origin";
      gcheck = "git checkout";
      gcredential = "git config credential.helper store";
    };

    initContent = lib.mkMerge [
      # Run fastfetch before plugins load
      (lib.mkOrder 500 ''
        if [[ $(tty 2>/dev/null) == *"pts"* ]]; then
            command -v fastfetch >/dev/null 2>&1 && fastfetch
            print -Pn "\e[34m%~\e[0m\n\e[35m❯\e[0m "
            _omp_placeholder=1
        fi
      '')
      ''
        export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

        if command -v eza >/dev/null 2>&1; then
            alias ls='eza -a --icons=always'
            alias ll='eza -al --icons=always'
            alias lt='eza -a --tree --level=1 --icons=always'
        else
            alias ll='ls -al'
        fi

        if command -v oh-my-posh >/dev/null 2>&1; then
            [[ -n ''${_omp_placeholder:-} ]] && { printf '\e[1A\r\e[J'; unset _omp_placeholder; }
            eval "$(oh-my-posh init zsh --strict --config "$HOME/.config/ohmyposh/zen.toml")"
        fi
      ''
    ];

    profileExtra = ''
      if [ -f "$HOME/.config/environment.d/wayland.conf" ]; then
          set -a
          source "$HOME/.config/environment.d/wayland.conf"
          set +a
      fi
    '';
  };

  programs.bash = {
    enable = true;
    shellAliases = {
      ".." = "cd ..";
      c = "clear";
      v = "nvim";
      ff = "fastfetch";
      gs = "git status";
      nixc = "cd ~/nixos && nvim .";
      nixp = "nvim ~/nixos/modules/system/packages.nix";
      nixs = "nix search nixpkgs";
      apply = "nh os switch ~/nixos";
      update = "nix flake update --flake ~/nixos && nh os switch ~/nixos";
    };
    initExtra = ''
      export EDITOR=nvim
      export FREETYPE_PROPERTIES="truetype:interpreter-version=40"
      export NH_FLAKE="/home/milan/nixos"
      export NEWT_COLORS_FILE="/home/milan/.config/newt/palette"
      export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

      if command -v eza >/dev/null 2>&1; then
          alias ls='eza -a --icons=always'
          alias ll='eza -al --icons=always'
      else
          alias ll='ls -al'
      fi

      command -v oh-my-posh >/dev/null 2>&1 && eval "$(oh-my-posh init bash --strict --config "$HOME/.config/ohmyposh/zen.toml")"
    '';
    profileExtra = ''
      if [ -f "$HOME/.config/environment.d/wayland.conf" ]; then
          set -a
          . "$HOME/.config/environment.d/wayland.conf"
          set +a
      fi
    '';
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    enableBashIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
    enableBashIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    enableZshIntegration = true;
    enableBashIntegration = true;
  };

  programs.yazi = {
    enable = true;
    enableZshIntegration = true;
    shellWrapperName = "y";
  };

  programs.bat.enable = true;

  # Prompt, Fastfetch, Btop
  xdg.configFile."ohmyposh/zen.toml".source = ./files/ohmyposh-zen.toml;
  xdg.configFile."fastfetch/config.jsonc".source = ./files/fastfetch.jsonc;
  xdg.configFile."fastfetch/nixos-logo.txt".source = ./files/nixos-logo.txt;
  xdg.configFile."btop/btop.conf".source = ./files/btop.conf;
}
