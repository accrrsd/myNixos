{ pkgs, config, lib, ... }:

{
  home.packages = with pkgs; [
    adw-gtk3 # GTK3 theme
    papirus-folders # recolor Papirus-Dark folders (driven by matugen post_hook)

    # libsForQt5.qt5ct # qt5ct
    # kdePackages.qt6ct # qt6ct

    # libsForQt5.qtstyleplugin-kvantum # Kvantum for Qt5
    # kdePackages.qtstyleplugin-kvantum # Kvantum for Qt6

    # addition for gtk theme in qt
    # qadwaitadecorations
    # qadwaitadecorations-qt6
    # qgnomeplatform
  ];

  # KISS. Qt theming is insane. PlatformTheme - something like backend, when style is frontend. 
  qt = {
    enable = true;
    # Match matugen's qt5ct/qt6ct color schemes and QT_QPA_PLATFORMTHEME=qt6ct.
    platformTheme.name = "qtct";
    style.name = "kvantum";
    qt5ctSettings.Appearance = {
      standard_dialogs = "xdgdesktopportal";
      style = config.qt.style.name;
    };
    qt6ctSettings.Appearance = {
      standard_dialogs = "xdgdesktopportal";
      style = config.qt.style.name;
    };
  };

  gtk = {
    enable = true;
    # works perfect for matugen, if you need change it - make sure you change matugen/config.toml part too.
    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
    gtk2.enable = false;
    # gtk 3-4 fix nix 26v
    gtk3 = {
      enable = true;
      theme = config.gtk.theme;
    };
    gtk4 = {
      enable = true;
      theme = config.gtk.theme;
    };
  };

  dconf.settings = {
    "org/gnome/desktop/interface" = {
      # For all dark stuff - I affraid of matugen conflict, but if matugen light work - its ok.
      gtk-theme = config.gtk.theme.name;
      color-scheme = "prefer-dark";
    };
  };

  xresources.properties = {
    "Xft.antialias" = 1;
    "Xft.hinting" = 1;
    "Xft.autohint" = 0;
    "Xft.hintstyle" = "hintslight";
    "Xft.rgba" = "rgb";
    "Xft.lcdfilter" = "lcddefault";
  };

  # also needed as home pkgs
  xdg.portal.extraPortals = with pkgs; [ xdg-desktop-portal-gtk ];

  # xdg.configFile."kded5rc".text = ''
  #   [Module-browserintegrationreminder]
  #   autoload=false

  #   [Module-device_automounter]
  #   autoload=false

  #   [Module-gtkconfig]
  #   autoload=false
  # '';

  xdg.configFile."kded6rc".text = ''
    [PlasmaBrowserIntegration]
    shownCount=4

    [Module-gtkconfig]
    autoload=false
  '';

  # User-writable Papirus copy for papirus-folders (run from matugen's
  # post_hook): it rewrites folder.svg symlinks inside the theme dir, which
  # needs a writable copy — ~/.local/share/icons shadows the read-only nix
  # store one. Papirus-Dark is a thin overlay whose symlinks (35 of them)
  # point into the sibling Papirus theme, so both must be copied together.
  # Store dirs are mode 555, hence the chmod steps: a read-only copy blocks
  # both rm -rf (previous copies) and papirus-folders' symlink rewrites.
  # Re-copied only when the store theme path changes (marker file).
  # NOTE (2026-12-24): disabled at the user's request for a reboot test. The
  # live icons in ~/.local/share/icons were already copied by a previous
  # activation, so nothing changes until a future rebuild alters the papirus
  # store path — at which point papirus-folders may fail to rewrite folder
  # symlinks. Uncomment the block below to re-enable.
  #   home.activation.papirusDarkUserCopy = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
  #     papirus_icons_src="${pkgs.papirus-icon-theme}/share/icons"
  #     papirus_dst="$HOME/.local/share/icons"
  #     papirus_marker="$papirus_dst/.papirus-dark-src"
  #     if [ ! -f "$papirus_marker" ] || [ "$(cat "$papirus_marker")" != "$papirus_icons_src/Papirus-Dark" ]; then
  #       run mkdir -p "$papirus_dst"
  #       # Make any previous copy writable first: unlinking inside a 555 dir
  #       # fails even for the owner, so rm -rf would abort the activation.
  #       for d in "$papirus_dst/Papirus" "$papirus_dst/Papirus-Dark"; do
  #         if [ -d "$d" ]; then
  #           run chmod -R u+w "$d"
  #         fi
  #       done
  #       # Only the two theme dirs are removed — never the whole icons dir,
  #       # which also holds hicolor/, distrobox/ and cursor-theme symlinks.
  #       run rm -rf "$papirus_dst/Papirus" "$papirus_dst/Papirus-Dark"
  #       run cp -a "$papirus_icons_src/Papirus" "$papirus_dst/Papirus"
  #       run cp -a "$papirus_icons_src/Papirus-Dark" "$papirus_dst/Papirus-Dark"
  #       # papirus-folders rewrites <size>/places/folder*.svg symlinks; that
  #       # needs write permission on those dirs (cp -a keeps the store's 555).
  #       run chmod -R u+w "$papirus_dst/Papirus" "$papirus_dst/Papirus-Dark"
  #       # Drop the prebuilt icon caches: they go stale after symlink rewrites
  #       # and gtk-update-icon-cache may be absent; GTK then reads index.theme
  #       # and directory listings directly.
  #       run rm -f "$papirus_dst/Papirus/icon-theme.cache" "$papirus_dst/Papirus-Dark/icon-theme.cache"
  #       echo "$papirus_icons_src/Papirus-Dark" > "$papirus_marker"
  #     fi
  #   '';
}