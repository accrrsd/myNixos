{ config, pkgs, lib, ... }:
let
  hyprExit = ''
    if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
      exit 1
    fi
    VERSION=$(hyprctl version | awk '/^Hyprland/ {print $2}' | cut -d'-' -f1)
    MINOR_VERSION=$(echo "$VERSION" | cut -d'.' -f2)
    if [ -n "$MINOR_VERSION" ] && [ "$MINOR_VERSION" -gt 54 ]; then
      hyprctl dispatch "hl.dsp.exit()"
    else
      hyprctl dispatch exit
    fi
  '';
in
{
  # use mkMerge to prevent same level options/config error
  config = lib.mkMerge [
    {
      # install via programs, so sddm can see it.
      programs.hyprland = {
        enable = true;
        xwayland.enable = true;
      };
    }

    (lib.mkIf config.programs.hyprland.enable {
      environment.systemPackages = with pkgs; [
        kitty # needed as base terminal
        hyprpolkitagent # auth
        hyprshot # screenshot tool specific for hyprland
        (writeShellScriptBin "hyprexit" hyprExit)
      ];

      xdg.portal.config = {
        common = {
          default = [ "hyprland" "gtk" ];
          "org.freedesktop.portal.Settings" = [ "gtk" ];
        };
        hyprland = {
          default = [ "hyprland" "gtk" ];
        };
      };

      xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-hyprland pkgs.xdg-desktop-portal-gtk ];
    })
  ];
}