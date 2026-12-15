{ lib, ... }:

{
  networking = {
    hostName = "nixos";
    networkmanager.enable = true;
    firewall = {
      enable = true;
      allowedUDPPorts = [ 5353 ]; # mDNS discovery (e.g. Spotify Connect / Soloist)
      # Allow Soloist's dynamic Zeroconf TCP port from local LAN (IPv4 & IPv6 link-local)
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

  # Tailscale (manual start via ts-on / ts-off)
  services.tailscale.enable = true;
  systemd.services.tailscaled.wantedBy = lib.mkForce [ ];

  # Authenticated time sync via Chrony + NTS (replaces systemd-timesyncd)
  services.chrony = {
    enable = true;
    enableNTS = true;
    servers = [
      "nts.time.nl"
      "ptbtime1.ptb.de"
      "nts.netnod.se"
      "time.cloudflare.com"
    ];
    extraConfig = ''
      minsources 2
    '';
  };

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
