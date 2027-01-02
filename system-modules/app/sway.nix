{ config, lib, pkgs, ... }:
let
  swayexit = pkgs.writeShellApplication {
    name = "swayexit";
    runtimeInputs = with pkgs; [ sway ];
    text = ''
      if [ -z "''${SWAYSOCK:-}" ]; then
        exit 1
      fi
      swaymsg exit
    '';
  };
in
{
  config = lib.mkMerge [
    {
      programs.sway = {
        enable = true;
        wrapperFeatures.gtk = true;
        extraOptions = [ "--unsupported-gpu" ];
      };
    }

    (lib.mkIf config.programs.sway.enable {
      environment.systemPackages = with pkgs; [
        autotiling-rs
        foot
        grim
        slurp
        wl-clipboard
        swayexit
      ];
    })
  ];
}
