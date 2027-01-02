# flake-modules

Standalone Nix flakes that are intentionally decoupled from the main system and home-manager configurations. Packages defined here are managed independently via `nix profile` rather than `home.packages` or `environment.systemPackages`.

## Why keep flakes here

- **Independent version pinning:** each subdirectory has its own `flake.nix` and `flake.lock`, so updating a package here does not require updating or rebuilding the system flake, and vice versa.
- **Isolated rebuilds:** system rebuilds (`nrebuild`) and home-manager switches (`hswitch`) never evaluate or rebuild anything in `flake-modules/`.
- **User-level installation:** packages are installed with `nix profile install` without `sudo` and land in `~/.nix-profile/bin`.

## When to add a new flake

Add a subdirectory here when a package meets one or more of these criteria:

- It is expensive to build or absent from the binary cache (for example, CUDA-enabled builds).
- You want to pin its `nixpkgs` revision separately from the system configuration.
- You want to upgrade or remove it manually without triggering a full system rebuild.

If a package is lightweight, cached, and expected to stay in sync with the system, keep it in `system-modules/` or `user-modules/` instead.

## Current contents

| Directory | Description |
| --- | --- |
| [`ai/`](ai/readme.md) | PyTorch for Python 3.12 and `llama.cpp` with CUDA support, pinned separately from the system config. |
| [`strata/`](strata/readme.md) | Strata inference engine built from source with CUDA support, pinned separately from the system config. |
| [`polystrata/`](polystrata/readme.md) | PolyStrata local AI inference platform and CLI/TUI wrapped in FHS, pinned separately from the system config. |

## Basic usage

From anywhere, install a named package from a standalone flake into your user profile:

```bash
nix profile install /nixos-config/flake-modules/ai#torch
# or
nix profile install /nixos-config/flake-modules/ai#llama-cpp
```

To update its pin and upgrade later:

```bash
cd /nixos-config/flake-modules/<name>
nix flake lock --update-input nixpkgs
nix profile upgrade <name>
```
