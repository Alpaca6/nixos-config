{
  description = "Milan's ThinkPad NixOS + Sway + Home Manager configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      ...
    }:
    let
      mkHost =
        {
          system,
          extraModules ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit self; };
          modules = [
            ./hosts/thinkpad
            { nixpkgs.hostPlatform = system; }

            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "hm-backup";
                extraSpecialArgs = { inherit self; };
                users.milan = import ./modules/home;
              };
            }
          ]
          ++ extraModules;
        };
    in
    {
      nixosConfigurations = {
        nixos = mkHost { system = "x86_64-linux"; };

        nixos-arm = mkHost {
          system = "aarch64-linux";
          extraModules = [
            (
              { lib, pkgs, ... }:
              {
                # Use the default cached kernel on ARM instead of building linuxPackages_latest
                boot.kernelPackages = pkgs.linuxPackages;
                hardware.cpu.amd.updateMicrocode = lib.mkForce false;
                hardware.cpu.intel.updateMicrocode = lib.mkForce false;
              }
            )
          ];
        };
      };
    };
}
