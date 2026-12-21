# src

Static assets used by the NixOS and Home Manager configuration, including wallpapers, 3D audio impulse responses for virtual surround sound, and an XDG menu definition.

## Layout

```text
src/
├── predefined-wallpaper/
├── sound-3d/
│   ├── A3D.wav
│   ├── SteamAudio.wav
│   ├── atmos.wav
│   ├── oal_dflt.wav
│   ├── razer.wav
│   └── sink-virtual-surround-7.1-hesuvi.nix
└── utils/
    └── application.menu
```

## Subdirectories

### `predefined-wallpaper/`

Collection of wallpaper image files (`.jpg`, `.jpeg`, `.png`) available for desktop theming and wallpaper selection:

- `1.jpg`, `2.jpg`, `21.jpeg`, `5.jpg`
- `aishot-1907.jpg`, `forest_fog_bw_157928_2560x1024.jpg`, `menhera.jpg`
- `mystical-trees.jpg`, `rofi.png`, `sunset.jpg`
- `test-pink.png`, `warm-forest.jpg`, `wp13717755.png`

Referenced by `user-modules/matugen/scripts/select-wallpaper.sh`, which searches `/nixos-config/src/predefined-wallpaper`.

### `sound-3d/`

Contains 14-channel HeSuVi HRTF `.wav` impulse response samples and a PipeWire filter-chain configuration generator:

- `A3D.wav`, `SteamAudio.wav`, `atmos.wav`, `oal_dflt.wav`, `razer.wav` — 3D audio convolver samples.
- `sink-virtual-surround-7.1-hesuvi.nix` — takes `{ hrtfPath }` and returns a PipeWire `libpipewire-module-filter-chain` config that exposes a `"Virtual Surround Sink"` using the specified HRTF WAV file.

Referenced by `user-modules/0_legacy/virtualSound.nix`, which sets `../src/sound-3d/oal_dflt.wav` as its default HRTF file.

### `utils/`

- `application.menu` — XDG application menu XML file used for menu categorization/layout.

## Related

- [Root README](../readme.md)
- [scripts/](../scripts/readme.md)
- [functions/](../functions/readme.md)
