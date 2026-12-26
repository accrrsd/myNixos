{
  description = "NixOS config for accrrsd-pc";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # Pinned to 25.11 solely for oldpkgs.pywalfox-native (see user-modules/matugen/default.nix).
    # Remove once pywalfox-native builds cleanly on the main nixpkgs channel.
    nixpkgs-old.url = "github:NixOS/nixpkgs/nixos-25.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    nixcord = {
      url = "github:4evy/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    astal.url = "github:aylur/astal";
    astal.inputs.nixpkgs.follows = "nixpkgs";
    ags.url = "github:aylur/ags";
    ags.inputs.nixpkgs.follows = "nixpkgs";
    zapret-discord-youtube = {
      url = "github:kartavkun/zapret-discord-youtube";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, nixpkgs-old, home-manager, ... }@inputs:
  let
    system = "x86_64-linux";
    overlay-old = final: prev: {
      oldpkgs = import nixpkgs-old {
        inherit system;
        config.allowUnfree = true;
      };
    };
    overlay-unstable = final: prev: {
      unstable = import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
    };
    # Note: if nixpkgs#600381 (aggregateModules requiring .ko.cer for unsigned
    # out-of-tree modules) regresses again, re-add the overlay from git history.
  in {
    nixosConfigurations.accrrsd-pc-nix = nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = { inherit inputs; }; 
      modules = [
        ./hardware-configuration.nix
        ../. 
        # nixos module version of HM
        inputs.home-manager.nixosModules.home-manager
        inputs.nix-flatpak.nixosModules.nix-flatpak
        {
          nixpkgs.overlays = [ overlay-unstable overlay-old ];
          nixpkgs.config.allowUnfree = true;
          # add module to home manager as nixos module
          home-manager.sharedModules = [
            inputs.nix-flatpak.homeManagerModules.nix-flatpak
          ];
        }
      ];
    };

    # standalone (hswitch) verison of HM. Works as preview, but do not save changes with reboot.
    homeConfigurations = {
      accrrsd = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [ overlay-unstable overlay-old ];
        };
        extraSpecialArgs = { inherit inputs; };
        modules = [ 
          ../users/accrrsd
          inputs.nix-flatpak.homeManagerModules.nix-flatpak
        ];
      };
    };
  };
}