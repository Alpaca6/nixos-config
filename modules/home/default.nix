{ ... }:

{
  imports = [
    ./shell.nix
    ./sway.nix
    ./waybar.nix
    ./apps.nix
    ./theming.nix
    ./services.nix
  ];

  home = {
    username = "milan";
    homeDirectory = "/home/milan";
    stateVersion = "26.11";
    enableNixpkgsReleaseCheck = false;
  };

  programs.home-manager.enable = true;

  xdg = {
    enable = true;
    userDirs = {
      enable = true;
      createDirectories = true;
    };
  };
}
