{ lib, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/system/nix.nix
    ../../modules/system/hardware.nix
    ../../modules/system/desktop.nix
    ../../modules/system/networking.nix
    ../../modules/system/packages.nix
  ];

  # Bootloader (5s menu with up to 10 rollback generations)
  boot.loader = {
    timeout = 5;
    efi.canTouchEfiVariables = true;
    systemd-boot = {
      enable = true;
      configurationLimit = 10;
    };
  };

  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

  # Locale & Timezone
  time.timeZone = "Europe/Brussels";
  i18n.defaultLocale = "en_US.UTF-8";

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # User Account
  users.users.milan = {
    isNormalUser = true;
    description = "Milan";
    shell = pkgs.zsh;
    extraGroups = [
      "networkmanager"
      "wheel"
      "video"
    ];
  };

  # Enable Zsh at system level without redundant global compinit/promptinit
  # (Home Manager / Oh-My-Zsh + Oh-My-Posh handle both once)
  programs.zsh = {
    enable = true;
    enableCompletion = false;
    promptInit = "";
  };

  # Default editor
  programs.vim = {
    enable = true;
    defaultEditor = true;
  };

  # Keep journald logs bounded
  services.journald.settings.Journal = {
    SystemMaxUse = "200M";
  };

  # Do NOT change this value
  system.stateVersion = "26.11";
}
