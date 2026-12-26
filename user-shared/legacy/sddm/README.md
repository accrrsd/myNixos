# SDDM lavender theme (kde-fallback greeter)

SDDM greeter theme + NixOS module (`system-modules.sddm.*`). The main config
disables SDDM and uses greetd + tuigreet instead (autologin into Hyprland, TUI
session picker after logout); see `systems/accrrsd-pc-nix/default.nix`. This
module stays imported but dormant (`system-modules.sddm.enable = false`) on the
main config, and is re-enabled (`lib.mkForce true`) by the `kde-fallback`
specialisation, where SDDM is the display manager for the Plasma desktop.

The greeter background is NOT bundled in the module: the caller passes it via
`system-modules.sddm.background` (the kde-fallback specialisation passes
`src/predefined-wallpaper/lavender-monoliths-and-blossoms.png`). When the
option is null, the theme builds without a background image (dark fallback
color from Main.qml); an image can always be dropped into
`system-modules.sddm.runtimeBackground` at runtime without a rebuild.
