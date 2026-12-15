{ lib, ... }:

{
  networking = {
    hostName = "nixos";
    networkmanager.enable = true;
    firewall.enable = true;
  };

  # Tailscale (manual start via ts-on / ts-off)
  services.tailscale.enable = true;
  systemd.services.tailscaled.wantedBy = lib.mkForce [ ];

  # LocalSend (installs package + opens TCP/UDP 53317 in firewall)
  programs.localsend = {
    enable = true;
    openFirewall = true;
  };

  # OpenSSH for remote access & recovery
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = true;
      PermitRootLogin = "no";
    };
  };
}
