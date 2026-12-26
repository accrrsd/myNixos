# user-modules

Reusable user-level Nix modules managed through home-manager. Machine user configurations import individual modules from this directory instead of duplicating application, desktop environment, and utility setup across hosts.

## Layout

```text
user-modules/
  ags.nix               AGS widget bar module (options under user-modules.ags)
  hyprland.nix          Hyprland window manager module
  niri.nix              Niri compositor module
  kitty.nix             Kitty terminal configuration
  nixcord.nix           Discord (Nixcord) configuration
  qt-gtk.nix            Qt and GTK theming integration
  matugen/              Material You color generation (config.toml, scripts/, templates/)
  rofi/                 Rofi launcher module (user-modules.rofi) and theme1/ styles
  zsh/                  Zsh shell configuration
  utils/                Shared utility modules and package lists (see utils/description.md)
  0_legacy/             Older or unused modules kept for reference
```

### Subdirectories

- `matugen/` contains `default.nix`, `config.toml`, helper scripts (`scripts/select-wallpaper.sh`, `scripts/clipboard-picker.sh`, `scripts/emoji-picker.sh`), and `templates/` (`.in` files for GTK, Hyprland, Kitty, Kvantum, Niri, OpenRGB, Pywalfox, Qtct, Rofi, Discord, and CSS colors).
- `rofi/` provides `default.nix` (with the `user-modules.rofi` option namespace, including `useMatugen`), `matugen-colors.rasi.in`, and `theme1/` `.rasi` files (`config.rasi`, `bemoji.rasi`, `bottom_large.rasi`, `wall_select.rasi`).
- `zsh/` holds shell setup in `default.nix`.
- `utils/` groups reusable helper modules and package sets: `code-libs.nix`, `general-packages.nix`, `mime-apps-merger.nix` (options under `user-modules.mimeApps`), and `wayland-utils.nix`. See [utils/description.md](utils/description.md).
- `0_legacy/` holds retired or inactive modules (`neovim.nix`, `orca.nix`, `stylix.nix`, `virtualSound.nix`) prefixed with `0_legacy/` so they stay out of the main directory listing.

## How Modules Are Consumed

User configurations import only the modules they need via relative paths. In `systems/accrrsd-pc-nix/users/accrrsd/default.nix`:

```nix
imports = [
  ../../../../user-modules/hyprland.nix
  ../../../../user-modules/niri.nix
  ../../../../user-modules/qt-gtk.nix
  ../../../../user-modules/nixcord.nix
  ../../../../user-modules/zsh
  ../../../../user-modules/ags.nix
  ../../../../user-modules/matugen
  ../../../../user-modules/utils/general-packages.nix
  ../../../../user-modules/utils/code-libs.nix
  ../../../../user-modules/kitty.nix
  ../../../../user-modules/rofi
];
```

Shared user configs in [user-shared](../user-shared/readme.md) also import or configure these modules directly—for example, `user-shared/accrrsd/settings.nix` imports `user-modules/utils/mime-apps-merger.nix` and sets `user-modules.mimeApps.associations`, and `user-shared/accrrsd/app/ags/default.nix` enables `user-modules.ags`.

## Conventions

- Modules that expose custom options use the `user-modules.<name>` namespace (for example, `user-modules.ags`, `user-modules.rofi`, `user-modules.mimeApps`).
- Desktop environment modules such as `hyprland.nix` and `niri.nix` expect the user's own config files to be supplied separately (see `user-shared/accrrsd/app/`).
- Prefixing a directory with `0_legacy/` marks deprecated or reference-only modules without deleting them.
