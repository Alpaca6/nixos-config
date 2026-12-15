{ ... }:

{
  nixpkgs.config.allowUnfree = true;

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      warn-dirty = false;
      trusted-users = [
        "root"
        "@wheel"
      ];
    };
  };

  # nh: clean rebuilds, automatic nvd package diffs, and rollback-safe GC
  # Keeps at least 5 recent generations + anything within 7 days
  programs.nh = {
    enable = true;
    flake = "/home/milan/nixos";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 7d --keep 5";
    };
  };

  # Allow prebuilt dynamically linked Linux binaries (e.g., Soloist) to run cleanly
  programs.nix-ld.enable = true;
}
