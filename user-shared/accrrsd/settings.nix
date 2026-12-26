{
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ../../user-modules/utils/mime-apps-merger.nix
  ];

  home = {
    username = "accrrsd";
    homeDirectory = "/home/accrrsd";
  };

  # auto update changed services
  systemd.user.startServices = true;

  news.display = "silent";

  home.pointerCursor = {
    enable = true;
    gtk.enable = true;
    x11.enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Classic";
    size = 20;
  };

  programs.git = {
    enable = true;
    settings.user.name = "Daniel";
    settings.user.email = "accrrsd@bk.ru";
  };

  xdg.enable = true;

  xdg.configFile."nixpkgs/config.nix".text = ''
    { allowUnfree = true; }
  '';

  user-modules.mimeApps.associations = {
    # browser: firefox
    "text/html" = "firefox.desktop";
    "x-scheme-handler/http" = "firefox.desktop";
    "x-scheme-handler/https" = "firefox.desktop";
    "x-scheme-handler/about" = "firefox.desktop";
    "x-scheme-handler/unknown" = "firefox.desktop";

    # file manager: thunar
    "inode/directory" = "thunar.desktop";

    # plain text / markdown: mousepad
    "text/plain" = "org.xfce.mousepad.desktop";
    "text/markdown" = "org.xfce.mousepad.desktop";

    # audio + video playback: vlc
    "audio/mpeg" = "vlc.desktop";
    "audio/mp3" = "vlc.desktop";
    "audio/ogg" = "vlc.desktop";
    "audio/opus" = "vlc.desktop";
    "audio/flac" = "vlc.desktop";
    "audio/wav" = "vlc.desktop";
    "audio/x-wav" = "vlc.desktop";
    "audio/mp4" = "vlc.desktop";
    "audio/aac" = "vlc.desktop";
    "audio/midi" = "vlc.desktop";
    "video/mp4" = "vlc.desktop";
    "video/x-matroska" = "vlc.desktop";
    "video/webm" = "vlc.desktop";
    "video/ogg" = "vlc.desktop";
    "video/x-msvideo" = "vlc.desktop";
    "video/quicktime" = "vlc.desktop";
    "video/mpeg" = "vlc.desktop";
    "video/x-flv" = "vlc.desktop";
    "video/3gpp" = "vlc.desktop";
    "video/x-m4v" = "vlc.desktop";

    # code / structured formats: vscode
    "application/json" = "code.desktop";
    "text/javascript" = "code.desktop";
    "application/javascript" = "code.desktop";
    "text/x-python" = "code.desktop";
    "text/x-shellscript" = "code.desktop";
    "text/x-script" = "code.desktop";
    "text/xml" = "code.desktop";
    "application/xml" = "code.desktop";

    # raster images: imv
    "image/png" = "imv.desktop";
    "image/jpeg" = "imv.desktop";
    "image/gif" = "imv.desktop";
    "image/webp" = "imv.desktop";
    "image/bmp" = "imv.desktop";
    "image/tiff" = "imv.desktop";
  };

  xdg.userDirs = {
    extraConfig = {
      XDG_GAME_DIR = "${config.home.homeDirectory}/Games";
      XDG_GAME_SAVE_DIR = "${config.home.homeDirectory}/Games/Saves";
    };
  };

  # home.activation.ensureTrashDir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
  #   trash_dir="${config.xdg.dataHome}/Trash"
  #   run mkdir -p "$trash_dir/files" "$trash_dir/info"
  #   run chmod 0700 "$trash_dir" "$trash_dir/files" "$trash_dir/info"
  # '';
}
