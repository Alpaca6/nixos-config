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

  # Bootloader
  boot.loader = {
    timeout = 5;
    efi.canTouchEfiVariables = true;
    systemd-boot = {
      enable = true;
      configurationLimit = 10;
    };
  };

  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

  # Locale & timezone
  time.timeZone = "Europe/Brussels";
  i18n.defaultLocale = "en_US.UTF-8";

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # User account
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

  # Zsh (completion and prompt managed by Home Manager)
  programs.zsh = {
    enable = true;
    enableCompletion = false;
    promptInit = "";
  };

  # Default editor
  programs.vim = {
    enable = true;
    defaultEditor = true;
    package = pkgs.vim-full;
  };

  # Journald
  services.journald.settings.Journal = {
    SystemMaxUse = "200M";
  };

  system.stateVersion = "26.11";
}
