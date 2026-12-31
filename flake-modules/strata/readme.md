# strata

[Strata](https://github.com/Niko1221/Strata) local AI inference engine (compiled from source with CUDA) and Terminal CLI/TUI (`strata-control`, wrapped in FHS) as a standalone flake, pinned and installed separately from the system configuration.

## Packages

- `strata` (`default`) — the prebuilt Strata Terminal CLI/TUI (`strata-control`) wrapped in `buildFHSEnv`, so its bundled Python runtime and any downloaded CUDA engines run cleanly on NixOS. Supports both interactive TUI (`strata launch`) and headless mode (`strata launch --no-tui`).
- `strata-engine` — the low-level `Niko1221/Strata` C++/CUDA inference engine compiled from source (`sm_86`). Installed as `strata-engine` to avoid colliding with `strata`.

## Why it is separate

- Building CUDA kernels from source is slow and not available in `cache.nixos.org`.
- Keeping it in `flake-modules/strata` with its own `flake.lock` ensures system rebuilds (`nrebuild`) and home-manager switches (`hswitch`) never evaluate or rebuild it.
- It can be installed, updated, and removed via `nix profile` without `sudo`.

## Usage

### Install

```bash
# Terminal CLI / TUI (default)
nix profile install /nixos-config/flake-modules/strata

# Optional: low-level CUDA engine built from source
nix profile install /nixos-config/flake-modules/strata#strata-engine
```

Or run temporarily without installing:

```bash
nix run /nixos-config/flake-modules/strata -- launch
nix run /nixos-config/flake-modules/strata -- launch --no-tui
nix run /nixos-config/flake-modules/strata#strata-engine -- --help
```

Common CLI/TUI commands:

```bash
strata launch            # guided model download, tuning, serving, and monitoring
strata launch --no-tui   # headless: serve, print address, and return
strata monitor           # terminal monitor
strata doctor            # component inventory
strata status            # telemetry snapshot
```

If the repository lives elsewhere, pass the path to `flake-modules/strata`.

Both binaries are linked into `~/.nix-profile/bin`, which is already on `PATH`.

### Upgrade

Update `nixpkgs` in `flake.lock` (or bump `version` and `src.hash` in `flake.nix`), then upgrade the profile entry:

```bash
cd /nixos-config/flake-modules/strata
nix flake lock --update-input nixpkgs
nix profile upgrade strata
```

### Remove

```bash
nix profile remove strata
```

## Notes

- **Pinned source:** built from `Niko1221/Strata` tag `v0.2.47` (`engine/` subdirectory).
- **Target GPU (`cudaCapabilities`):** pinned to `[ "8.6" ]` (RTX 3070 Ti, Ampere `sm_86`), which is converted to `-DCMAKE_CUDA_ARCHITECTURES=86`. To target another GPU, check your compute capability with:

  ```bash
  nvidia-smi --query-gpu=name,compute_cap --format=csv
  ```

  and update `cudaCapabilities` in `flake.nix`.
- **CUDA toolkit & unfree:** `config.allowUnfree = true` is set because NVIDIA CUDA toolkit packages are unfree. `cudaPackages.backendStdenv` is used so the host C++ compiler matches what `nvcc` supports.
- **No tests in build:** `STRATA_BUILD_TESTS=OFF` and `doCheck = false` skip the test suite since the Nix build sandbox has no GPU access.
- **Manual install phase:** upstream `engine/CMakeLists.txt` does not define CMake `install()` rules, so `installPhase` copies the built `strata` binary to `$out/bin/strata`.
- **Version 0.2.47:** pinned `nixpkgs` matches `flake-modules/ai` (`nixos-26.11`, CUDA 13.5).
