{
  pkgs,
  ...
}:
{
  imports = [
    ../../../../user-shared/accrrsd/settings.nix
    ../../../../user-shared/accrrsd/app/ssh.nix

    # de home modules
    ../../../../user-modules/hyprland.nix
    ../../../../user-modules/sway.nix
    ../../../../user-modules/river.nix
    # ../../../../user-modules/niri.nix # disabled together with the system niri module

    # apps and deps
    ../../../../user-modules/qt-gtk.nix
    ../../../../user-modules/nixcord.nix
    ../../../../user-modules/zsh
    ../../../../user-modules/ags.nix
    ../../../../user-modules/matugen # locks kdeglobal
    ../../../../user-modules/utils/general-packages.nix
    ../../../../user-modules/utils/code-libs.nix

    # apps with minimal config
    ../../../../user-modules/foot.nix
    ../../../../user-modules/kitty.nix
    ../../../../user-modules/tmux.nix
    ../../../../user-modules/rofi
    
    #app configs
    ../../../../user-shared/accrrsd/app/hyprland
    ../../../../user-shared/accrrsd/app/hyprlock
    # ../../../../user-shared/accrrsd/app/niri # disabled together with the system niri module
    ../../../../user-shared/accrrsd/app/ags
    ../../../../user-shared/accrrsd/app/ohmyposh
    ../../../../user-shared/accrrsd/app/agy
    ../../../../user-shared/accrrsd/app/opencode
    ../../../../user-shared/accrrsd/app/pi
    ../../../../user-shared/accrrsd/app/summarize
  ];

  # hyprland
  user-shared.hyprland.useMatugen = true;
  # offset 800x taken by eye. In differend monitor setup it should be more meth based, like 840x
  # 
  wayland.windowManager.hyprland.extraConfig = ''
    hl.monitor({output="HDMI-A-1",mode="5120x1440@144.00", position="0x0", scale=1})
    hl.monitor({output="DP-3",mode="3440x1440@144.00", position="1100x-1440", scale=1})
    hl.workspace_rule({ workspace = "10", monitor = "DP-3", default = true, persistent = true })
  '';

  # niri (disabled together with the niri modules above; kept here for easy re-enabling)
  # user-shared.niri.useMatugen = true;
  # user-shared.niri.extraConfig = ''
  #   output "HDMI-A-1" {
  #       mode "5120x1440@143.999"
  #       scale 1.0
  #   }
  # '';

  # rofi
  user-modules.rofi.useMatugen = true;

  # GTK/Thunar quick-access bookmarks (left sidebar). Repo-managed. force = true
  # because Thunar/user edits replace the HM symlink with a regular file, and
  # HM activation fails when it cannot back that file up (the existing
  # .hm-backup would be clobbered). Line format: <uri> [optional label].
  xdg.configFile."gtk-3.0/bookmarks" = {
    force = true;
    text = ''
      file:///home/accrrsd/Downloads
      file:///home/accrrsd/AppImages
    '';
  };

  home.stateVersion = "25.11";

  home.packages = with pkgs; [
    # audio, video, image
      ffmpeg
      vlc
      yt-dlp
      audacity # audio editor
      kdePackages.kdenlive # video editor
      inkscape # vector editor

    # desktop apps
      telegram-desktop
      google-chrome
      obsidian

    # tech stuff
      lazygit
      htop
      btop
      # ngrok # allows live tunneling, for example - use local ai proxi
      # disabled: bin.ngrok.com CDN unreachable from this network (no IPv6 route,
      # IPv4 TLS reset). Re-enable when a network can reach it. 

    # gaming
      wineWow64Packages.stable
      protonup-qt

    # ai stuff
      sillytavern
      lmstudio
      # antigravity-cli (`agy`) lives in user-shared/accrrsd/app/agy now:
      # it's rebuilt there with the eligibility patch (region gate off) baked
      # in, since the unpatched binary is unusable in Russia.
      # llama-cpp moved to flake-modules/ai (install: nix profile install .../flake-modules/ai#llama-cpp)
      # opencode config, bagy/dagy subagent wrappers, and the
      # bagy-delegation skill are repo-managed via
      # user-shared/accrrsd/app/opencode (HM-linked into ~/.config/opencode).
      #
      # Other agent skills are NOT repo-managed: they live in ~/.agents/skills
      # (opencode picks them up directly). Installed imperatively via the
      # `skills` CLI (skills.sh), e.g. aihero.dev "Skills for Real Engineers":
      #   npx skills@latest add mattpocock/skills -g -a opencode -s '*' -y
      # npx/nodejs comes from `nodejs` in user-modules/utils/code-libs.nix.
      # Manage: npx skills ls -g | npx skills update -g | npx skills remove <name> -g
      opencode

    # no category
      qbittorrent # torrent
      linux-wallpaperengine # live wallpaper 
  ];

  # example of flatpack usage in user modules
  services.flatpak.packages = [
    "org.prismlauncher.PrismLauncher"
  ];

  services.flatpak.overrides = {
    "org.prismlauncher.PrismLauncher" = {
      Context = {
        filesystems = [
          # or just "host"
          # "/mnt/hdd1:create"
          "host"
        ];
      };
    };
  };
}