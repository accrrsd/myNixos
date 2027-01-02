{ config, pkgs, lib, ... }:
let
  hyprexit = pkgs.writeShellApplication {
    name = "hyprexit";
    runtimeInputs = with pkgs; [ hyprland gawk coreutils ];
    text = ''
      if [ -z "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        exit 1
      fi
      VERSION="$(hyprctl version | awk '/^Hyprland/ {print $2}' | cut -d'-' -f1)"
      MAJOR_VERSION="$(echo "$VERSION" | cut -d'.' -f1)"
      MINOR_VERSION="$(echo "$VERSION" | cut -d'.' -f2)"
      if [ -n "$MAJOR_VERSION" ] && [ -n "$MINOR_VERSION" ] && {
        [ "$MAJOR_VERSION" -gt 0 ] || { [ "$MAJOR_VERSION" -eq 0 ] && [ "$MINOR_VERSION" -gt 54 ]; }
      }; then
        hyprctl dispatch "hl.dsp.exit()"
      else
        hyprctl dispatch exit
      fi
    '';
  };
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
        foot # main terminal
        kitty # fallback terminal
        hyprpolkitagent # auth
        hyprshot # screenshot tool specific for hyprland
        hyprexit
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