# polystrata

[PolyStrata](https://github.com/simplexai-labs/PolyStrata) local AI inference platform and Terminal CLI/TUI (`polystrata-linux-x86_64.tar.gz`, wrapped in FHS) as a standalone flake, pinned and installed separately from the system configuration.

## Packages

- `polystrata` (`default`) — the prebuilt PolyStrata bundle wrapped in `buildFHSEnv`, so its bundled Python runtime and any downloaded CUDA engines run cleanly on NixOS.

## Why it is separate

- Keeping it in `flake-modules/polystrata` with its own `flake.lock` ensures system rebuilds (`nrebuild`) and home-manager switches (`hswitch`) never evaluate or rebuild it.
- It can be installed, updated, and removed via `nix profile` without `sudo`.

## Usage

### Install

```bash
nix profile install /nixos-config/flake-modules/polystrata
```

Or run temporarily without installing:

```bash
nix run /nixos-config/flake-modules/polystrata -- --help
```

If the repository lives elsewhere, pass the path to `flake-modules/polystrata`.

The `polystrata` binary is linked into `~/.nix-profile/bin`, which is already on `PATH`.

### Upgrade

Update `nixpkgs` in `flake.lock` (or bump `version` and `polystrataSrc.hash` in `flake.nix`), then upgrade the profile entry:

```bash
cd /nixos-config/flake-modules/polystrata
nix flake lock --update-input nixpkgs
nix profile upgrade polystrata
```

### Remove

```bash
nix profile remove polystrata
```

## Notes

- **Pinned release:** `simplexai-labs/PolyStrata` tag `v0.2.20-poly.20` (`polystrata-linux-x86_64.tar.gz`).
- **CUDA libraries & unfree:** `config.allowUnfree = true` is set for `cudaPackages.cuda_cudart` and `cudaPackages.libcublas` inside the FHS environment.
- **Pinned nixpkgs:** matches `flake-modules/ai` and `flake-modules/strata` (`nixos-26.11`).
