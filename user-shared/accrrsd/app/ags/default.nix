{ pkgs, ... }:
{
  # Enable AGS and pass package names as strings
  user-modules.ags = {
    enable = true;
    extraPackages = [ "notifd" "apps" "wireplumber" "tray" "mpris" ];
  };

  programs.ags.configDir = ./src;
  home.packages = [
    pkgs.imagemagick
    pkgs.libqalculate
    pkgs.libnotify
    pkgs.mpv
  ];

  # Write configuration JSON file and shared assets (deduplicated under src/).
  # Installed into ~/.local/share/ags-data, NOT ~/.local/share/ags: the AGS
  # home-manager module makes that directory a symlink to the js-lib store
  # path, and HM refuses to install files whose realpath escapes $HOME through
  # it. ~/.config/ags is off-limits too — programs.ags.configDir symlinks it
  # to the read-only source tree, so sibling xdg.configFile."ags/..." entries
  # would hit the same check.
  xdg.configFile."ags-settings.json".source = ./ags-settings.json;
  xdg.dataFile."ags-data/emoji-list.txt".source = ../../../../src/emoji-list.txt;
  xdg.dataFile."ags-data/predefined-wallpaper".source = ../../../../src/predefined-wallpaper;

  # mpv has no built-in MPRIS; load the mpv-mpris C plugin so MPRIS clients
  # can see and control mpv playback.
  xdg.configFile."mpv/mpv.conf".text = ''
    script=${pkgs.mpvScripts.mpris}/share/mpv/scripts/mpris.so
  '';
}
