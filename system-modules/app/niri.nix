{ config, lib, pkgs, ... }:
{
  # use mkMerge to prevent same level options/config error
  config = lib.mkMerge [
    {
      # install via programs, so sddm can see it.
      programs.niri.enable = true;
    }

    (lib.mkIf config.programs.niri.enable {
      environment.systemPackages = with pkgs; [
        alacritty # needed as base terminal
        grim # Wayland screenshot tool (used by Niri binds)
        slurp # Wayland region selector for grim
      ];
    })
  ];
}