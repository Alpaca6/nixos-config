{ lib, ... }:

{
  networking = {
    hostName = "nixos";
    networkmanager.enable = true;
    firewall = {
      enable = true;
      allowedUDPPorts = [ 5353 ]; # mDNS
      # LAN Zeroconf dynamic TCP ports
      extraCommands = ''
        iptables -A nixos-fw -s 192.168.0.0/16 -p tcp --dport 1024:65535 -j nixos-fw-accept
        ip6tables -A nixos-fw -s fe80::/10 -p tcp --dport 1024:65535 -j nixos-fw-accept
      '';
      extraStopCommands = ''
        iptables -D nixos-fw -s 192.168.0.0/16 -p tcp --dport 1024:65535 -j nixos-fw-accept || true
        ip6tables -D nixos-fw -s fe80::/10 -p tcp --dport 1024:65535 -j nixos-fw-accept || true
      '';
    };
  };

  # Tailscale (manual start)
  services.tailscale.enable = true;
  systemd.services.tailscaled.wantedBy = lib.mkForce [ ];

  # Time sync (Chrony + NTS)
  services.chrony = {
    enable = true;
    enableNTS = true;
    servers = [
      "nts.time.nl"
      "ptbtime1.ptb.de"
      "nts.netnod.se"
      "time.cloudflare.com"
      "nts.teambelgium.net"
    ];
    extraConfig = ''
      minsources 2
    '';
  };

  # LocalSend
  programs.localsend = {
    enable = true;
    openFirewall = true;
  };

  # SSH
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = true;
      PermitRootLogin = "no";
    };
  };

  # Printing
  services.printing.enable = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };
}
