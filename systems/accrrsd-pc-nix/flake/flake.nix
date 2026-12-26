{
  description = "NixOS config for accrrsd-pc";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-old.url = "github:NixOS/nixpkgs/nixos-25.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    nixcord.url = "github:4evy/nixcord";
    astal.url = "github:aylur/astal";
    astal.inputs.nixpkgs.follows = "nixpkgs";
    ags.url = "github:aylur/ags";
    ags.inputs.nixpkgs.follows = "nixpkgs";
    zapret-discord-youtube.url = "github:kartavkun/zapret-discord-youtube";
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
    # # Workaround for nixpkgs#600381 (nixos-26.11 kmod aggregator regression):
    # # the stock aggregator unconditionally concatenates per-module `.ko.cer`
    # # signature files for every out-of-tree module, so unsigned modules built
    # # from a custom Makefile (vmware's vmmon/vmnet) break the module closure
    # # with `cat: misc/vmmon.ko.cer: No such file or directory` (exit 123).
    # # This re-implements pkgs.aggregateModules identically, except missing
    # # `.ko.cer` files are skipped instead of fatal. Remove once upstream fixes
    # # the aggregator.
    # overlay-kernel-module-certs = final: prev: {
    #   aggregateModules = modules:
    #     final.buildEnv {
    #       name = "kernel-modules";
    #       paths = modules;
    #       pathsToLink = [ "/lib/modules" "/etc/depmod.d" ];
    #       postBuild = ''
    #         source ${final.stdenvNoCC}/setup

    #         if ! test -d "$out/lib/modules"; then
    #           echo "No modules found."
    #           exit 0
    #         fi

    #         kernelVersion=$(cd $out/lib/modules && ls -d *)
    #         if test "$(echo $kernelVersion | wc -w)" != 1; then
    #            echo "inconsistent kernel versions: $kernelVersion"
    #            exit 1
    #         fi

    #         echo "kernel version is $kernelVersion"

    #         shopt -s extglob

    #         if test -w $out/lib/modules/$kernelVersion; then
    #             rm -f $out/lib/modules/$kernelVersion/modules.!(builtin*|order*|cer)
    #             ${final.kmod}/bin/depmod -b $out -C $out/etc/depmod.d -a $kernelVersion
    #             cd -- "$out/lib/modules/$kernelVersion"

    #             cp --no-preserve=mode,ownership --remove-destination \
    #               -- "$(readlink -f modules.cer)" modules.cer
    #             sed "1,$(wc -l < modules.order)d; s/\.ko.*/.ko.cer/" modules.dep \
    #                 | while IFS= read -r cert; do
    #                     if test -f "$cert"; then
    #                         cat "$cert"
    #                     fi
    #                   done >> modules.cer
    #         fi
    #       '';
    #     };
    # };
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
          nixpkgs.overlays = [ overlay-unstable overlay-old  ]; # overlay-kernel-module-certs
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