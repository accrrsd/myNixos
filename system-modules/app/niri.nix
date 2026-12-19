{ config, lib, pkgs, ... }:
{
  # use mkMerge to prevent same level options/config error
  config = lib.mkMerge [
    {
      # install via programs, so sddm can see it.
      programs.niri.enable = true;
    }

    (lib.mkIf config.programs.hyprland.enable {
      environment.systemPackages = with pkgs; [
        alacritty # needed as base terminal
      ];
    })
  ];
}