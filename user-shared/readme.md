# user-shared

Shared home-manager configuration for individual users across machines. Each top-level subdirectory is named after the username it configures (currently `accrrsd/`).

## Layout

```text
user-shared/
  accrrsd/
    settings.nix        Base user settings, cursor, git, XDG dirs, MIME defaults
    app/
      ags/              AGS widget bar config (default.nix, src/, ags-settings*.json)
      hyprland/         Hyprland config (default.nix, config/, color-scheme/, thunar-uca.xml)
      niri/             Niri config (default.nix, config/, color-scheme/)
      ohmyposh/         Oh My Posh prompt config (default.nix, config.json)
      ssh.nix           SSH agent and client settings
    wallpapers/         User wallpaper assets (evangelion-wide.jpg)
```

## Key Files

### `accrrsd/settings.nix`

Defines baseline home-manager settings shared across hosts for `accrrsd`:

- `home.username` and `home.homeDirectory` (`/home/accrrsd`).
- `systemd.user.startServices = true` and `news.display = "silent"`.
- `home.pointerCursor` configured with `pkgs.bibata-cursors` (`Bibata-Modern-Classic`, size `20`) for GTK and X11.
- `programs.git` identity settings.
- `xdg.enable = true` and `xdg.userDirs.extraConfig` (`XDG_GAME_DIR`, `XDG_GAME_SAVE_DIR`).
- `user-modules.mimeApps.associations` (imported from [user-modules](../user-modules/readme.md)) mapping browser, file manager, text, media, code, and image types to default desktop entries.
- `home.activation.ensureTrashDir` to ensure `$XDG_DATA_HOME/Trash/{files,info}` exist with `0700` permissions.

### `accrrsd/app/`

Per-application user configurations that pair with modules from [user-modules](../user-modules/readme.md):

- `ags/` enables `user-modules.ags` with extra packages (`notifd`, `apps`, `wireplumber`), sets `programs.ags.configDir = ./src`, installs `pkgs.libqalculate` and `pkgs.libnotify`, and links `ags-settings.json` to `~/.config/ags-settings.json`. Also includes `ags-settings.schema.json`.
- `hyprland/` exposes `options.user-shared.hyprland` (`useMatugen`, `configType` as `"lua"` or `"hyprconf"`, and `terminal`). It installs `imv`, `thunar`, and `mousepad`, configures Mousepad via `dconf.settings`, links `config/` and `color-scheme/` under `~/.config/hypr/`, generates `~/.config/Thunar/uca.xml` from `thunar-uca.xml` (replacing `@terminal@`), and loads the chosen config scheme.
- `niri/` exposes `options.user-shared.niri` (`useMatugen`, `extraConfig`) and writes `~/.config/niri/config-files`, `color-schemes/niri-matugen.kdl`, and `config.kdl`.
- `ohmyposh/` enables `programs.oh-my-posh` with zsh and bash integration using `config.json`.
- `ssh.nix` enables `services.ssh-agent` and `programs.ssh` with `AddKeysToAgent = "yes"`, default key `~/.ssh/id_rsa`, and `IdentitiesOnly = "yes"` for `github.com`.

## How It Is Consumed

Machine user configs import files from `user-shared/<username>/` via relative paths. In `systems/accrrsd-pc-nix/users/accrrsd/default.nix`:

```nix
imports = [
  ../../../../user-shared/accrrsd/settings.nix
  ../../../../user-shared/accrrsd/app/ssh.nix
  # ...user-modules imports...
  ../../../../user-shared/accrrsd/app/hyprland
  ../../../../user-shared/accrrsd/app/niri
  ../../../../user-shared/accrrsd/app/ags
  ../../../../user-shared/accrrsd/app/ohmyposh
];
```

Host-specific overrides (such as monitor layout, `user-shared.hyprland.configType`, and `user-shared.niri.extraConfig`) are then set in that machine's `users/<username>/default.nix`.
