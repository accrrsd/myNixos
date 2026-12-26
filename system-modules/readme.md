# system-modules/

This directory contains reusable system-level NixOS modules consumed by the machine configurations in [../systems/readme.md](../systems/readme.md). Modules are split by purpose into hardware configuration, system-wide applications/desktops, and legacy modules kept for reference.

## Structure

```text
system-modules/
├── hardware/
│   ├── amd-gpu.nix
│   ├── bluetooth.nix
│   ├── disk-mount.nix
│   ├── keyboard-layout.nix
│   ├── liquidctl.nix
│   ├── networking.nix
│   ├── nvidia.nix
│   ├── printing.nix
│   ├── region.nix
│   ├── smooth-fonts.nix
│   ├── sound.nix
│   ├── swap.nix
│   ├── systemd.nix
│   ├── usb.nix
│   ├── virtualization.nix
│   └── vr.nix
├── app/
│   ├── clash-verge.nix
│   ├── hyprland.nix
│   ├── niri.nix
│   ├── razer-peripherals.nix
│   ├── rgb-control.nix
│   ├── sing-box.nix
│   ├── steam.nix
│   ├── zapret-discord-youtube.nix
│   └── zsh.nix
└── 0_legacy/
    ├── grub-boot.nix
    ├── sing-box.nix
    └── zerotier.nix
```

## Subdirectories

- `hardware/`: Hardware, kernel, peripheral, and core OS subsystem modules (GPUs, Bluetooth, disk mounting, audio, networking, printing, keyboard layout, virtualization, VR, swap, USB, systemd, fonts, and `liquidctl`).
- `app/`: System-wide application, window manager, shell, and service modules (Hyprland, Niri, Steam, Zsh, Razer peripherals, RGB control, Clash Verge, and `zapret-discord-youtube`).
- `0_legacy/`: Old or deprecated modules kept in the repository for reference or older setups (`grub-boot.nix`, `sing-box.nix`, `zerotier.nix`). The `0_` prefix sorts this directory first and signals that its modules are not part of the active default set.

## How Modules Are Imported

System flakes (`systems/<host>/flake/flake.nix`) do not import files from `system-modules/` directly. Instead, the flake imports `../.`, which loads `systems/<host>/default.nix`. Modules are then pulled in via relative paths from two places:

1. Shared defaults in `systems/general.nix`:

```nix
imports = [
  ../system-modules/hardware/region.nix
  ../system-modules/hardware/sound.nix
  ../system-modules/hardware/networking.nix
  ../system-modules/hardware/printing.nix
  ../system-modules/hardware/virtualization.nix
  ../system-modules/hardware/systemd.nix
  ../system-modules/hardware/keyboard-layout.nix
];
```

2. Host-specific overrides in `systems/<host>/default.nix` (for example, `systems/accrrsd-pc-nix/default.nix`):

```nix
imports = [
  ../general.nix
  ./users

  ../../system-modules/hardware/nvidia.nix
  ../../system-modules/hardware/disk-mount.nix
  ../../system-modules/hardware/virtualization.nix
  ../../system-modules/hardware/bluetooth.nix
  ../../system-modules/hardware/smooth-fonts.nix
  ../../system-modules/hardware/liquidctl.nix

  ../../system-modules/app/steam.nix
  ../../system-modules/app/razer-peripherals.nix
  ../../system-modules/app/rgb-control.nix
  ../../system-modules/app/zsh.nix
  ../../system-modules/app/zapret-discord-youtube.nix
  ../../system-modules/app/hyprland.nix
  ../../system-modules/app/niri.nix
];
```

Some modules expose custom options under the `system-modules.*` namespace (for example, `system-modules.liquidctl`, `system-modules.bluetooth.syncWithWindows`, and `system-modules.diskMount`).

## Naming Conventions

- All module files use lowercase `kebab-case` with a `.nix` extension (e.g., `disk-mount.nix`, `keyboard-layout.nix`, `zapret-discord-youtube.nix`).
- Numeric prefixes like `0_legacy/` are used to distinguish archived/deprecated directories.
