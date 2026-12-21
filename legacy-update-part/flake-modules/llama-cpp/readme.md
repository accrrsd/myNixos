# llama-cpp

`llama.cpp` built with CUDA support as a standalone flake, pinned and installed separately from the system configuration.

## Why it is separate

Previously, `llama-cpp` with `cudaSupport = true` was listed in `home.packages` inside the system flake. Because CUDA packages are not in the `cache.nixos.org` binary cache, every `nrebuild` that triggered a rebuild of `llama-cpp` had to compile ~750 CUDA objects, taking nearly an hour.

Keeping it in its own flake with its own `flake.lock` avoids that:

- System rebuilds (`nrebuild`) do not see or rebuild it.
- Its `nixpkgs` revision and dependencies are pinned in `flake.lock` until explicitly updated.
- It is installed and upgraded via `nix profile` without `sudo`.

## Usage

### Install

Run once to build and install the CUDA package:

```bash
nix profile install /nixos-config/flake-modules/llama-cpp#default
```

If the repository lives elsewhere, pass the path to `flake-modules/llama-cpp`.

Binaries (`llama-cli`, `llama-server`, `llama-bench`, and related tools) are installed into `~/.nix-profile/bin`, which is already on `PATH`.

### Upgrade

When you want a newer version, update the lock file and upgrade the profile entry:

```bash
cd /nixos-config/flake-modules/llama-cpp
nix flake lock --update-input nixpkgs
nix profile upgrade llama-cpp
```

### Remove

```bash
nix profile remove llama-cpp
```

## GPU architecture configuration

`flake.nix` sets the target CUDA compute capability explicitly:

```nix
config.cudaCapabilities = [ "8.6" ]; # RTX 3070 Ti (Ampere, sm_86)
```

How this takes effect:

1. `config.cudaCapabilities` is a standard `nixpkgs` option (`pkgs/top-level/config.nix`) taking a list of `"X.Y"` major.minor compute capability strings.
2. It is passed into `cudaPackages.backendStdenv`, which configures the CUDA toolchain.
3. The `llama-cpp` derivation forwards these capabilities to CMake as `-DCMAKE_CUDA_ARCHITECTURES=86` (via `cudaPackages.flags.cmakeCudaArchitecturesString`).

By default, without this option, `nixpkgs` builds device code for all architectures supported by the CUDA version, which causes the ~1-hour build time. Restricting it to `8.6` makes `nvcc` compile only for the target GPU and reduces build time dramatically.

### Changing the target GPU

1. Check your GPU's compute capability:

   ```bash
   nvidia-smi --query-gpu=name,compute_cap --format=csv
   ```

   Alternatively, run `nvidia-smi` and look up the model in NVIDIA's compute capability table.

2. Update `config.cudaCapabilities` in `flake.nix` using `"X.Y"` format. For example, for an RTX 4090 (Ada, `sm_89`):

   ```nix
   config.cudaCapabilities = [ "8.9" ];
   ```

   Multiple architectures are supported (for example `[ "8.6" "8.9" ]`), though each additional entry increases build time.

3. Reinstall so the profile picks up the new derivation:

   ```bash
   nix profile install /nixos-config/flake-modules/llama-cpp#default
   ```

## Additional notes

- `doCheck = false` is set in `flake.nix` to skip the test suite, keeping builds faster and preventing failures in build environments without a GPU.
- The `llama.cpp` version comes from the `nixpkgs` input pinned in `flake.lock` (currently tracking `github:NixOS/nixpkgs/nixos-26.11`). Updating `nixpkgs` updates `llama.cpp`.
- If a machine needs a different package set, keep it here and install via `nix profile` rather than adding it to the system flake.
