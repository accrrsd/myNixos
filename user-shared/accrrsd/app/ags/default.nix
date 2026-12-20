{ pkgs, ... }:
{
  # Enable AGS and pass package names as strings
  user-modules.ags = {
    enable = true;
    extraPackages = [ "notifd" "apps" "wireplumber" ];
  };

  programs.ags.configDir = ./src;
  home.packages = [
    pkgs.libqalculate
    pkgs.libnotify
  ];

  # Write configuration JSON file
  xdg.configFile."ags-settings.json".source = ./ags-settings.json;
}