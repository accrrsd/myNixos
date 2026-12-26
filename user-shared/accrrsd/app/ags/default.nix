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
    pkgs.yt-dlp
  ];

  # Write configuration JSON file
  xdg.configFile."ags-settings.json".source = ./ags-settings.json;

  # mpv has no built-in MPRIS; load the mpv-mpris C plugin so MPRIS clients
  # (e.g. the legacy MusicPlayer widget in legacy/ags-music-player/) can see
  # and control mpv playback.
  xdg.configFile."mpv/mpv.conf".text = ''
    script=${pkgs.mpvScripts.mpris}/share/mpv/scripts/mpris.so
  '';
}
