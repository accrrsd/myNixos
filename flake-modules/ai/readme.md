# ai

PyTorch for Python 3.12 (CUDA build) and `llama.cpp` with CUDA support as a single standalone flake, pinned and installed separately from the system configuration.

## Why it is separate

- `pkgs.python312Packages.torch` (and its CUDA/Triton stack) is a heavy build that significantly slows down system evaluation and rebuilds. It is no longer provided to AppImages via `programs.appimage.package` `extraPkgs` in `systems/accrrsd-pc-nix/default.nix`.
- Previously, `llama-cpp` with `cudaSupport = true` was listed in `home.packages` inside the system flake. Because CUDA packages are not in the `cache.nixos.org` binary cache, every `nrebuild` that triggered a rebuild of `llama-cpp` had to compile ~750 CUDA objects, taking nearly an hour.

Keeping both in their own flake with its own `flake.lock` avoids that:

- System rebuilds (`nrebuild`) do not see or rebuild them.
- Their `nixpkgs` revision and dependencies are pinned in `flake.lock` until explicitly updated.
- They are installed and upgraded via `nix profile` without `sudo`.

## Usage

There is no `default` output — install using the explicit package names (`#torch` or `#llama-cpp`).

### Install

```bash
# PyTorch (Python 3.12)
nix profile install /nixos-config/flake-modules/ai#torch

# llama.cpp (CUDA)
nix profile install /nixos-config/flake-modules/ai#llama-cpp
```

If the repository lives elsewhere, pass the path to `flake-modules/ai`.

For `llama-cpp`, binaries (`llama-cli`, `llama-server`, `llama-bench`, and related tools) are installed into `~/.nix-profile/bin`, which is already on `PATH`.

### Upgrade

Update the lock file and upgrade each entry shown by `nix profile list`:

```bash
cd /nixos-config/flake-modules/ai
nix flake lock --update-input nixpkgs
nix profile upgrade <entry-name>
```

### Remove

```bash
nix profile remove <entry-name>
```

## Notes

- **Pinned nixpkgs:** `flake.lock` is pinned to `1fbe61b5b2777efca71359c92e61e1a638760997` (`nixos-26.11`), matching the system configuration's `nixpkgs` pin. Because the torch `pkgs` configuration matches the system's (`config.allowUnfree = true`, no `cudaCapabilities`), the `python312Packages.torch` derivation is identical to the system's and already-built outputs are reused from the binary cache.
- **Two `pkgs` imports on purpose:** `flake.nix` imports `nixpkgs` twice — `pkgsTorch` omits `config.cudaCapabilities` to preserve hash identity and cache reuse, while `pkgsLlama` sets `config.cudaCapabilities = [ "8.6" ]` to avoid an all-architecture CUDA build. `llama-cpp` is not unfree, so `pkgsLlama` does not need `allowUnfree`.
- **`doCheck = false`:** Set on `llama-cpp` to skip the test suite, keeping builds faster and preventing failures in build environments without a GPU.

## GPU architecture configuration (`llama-cpp`)

`pkgsLlama` sets the target CUDA compute capability explicitly:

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
   nix profile install /nixos-config/flake-modules/ai#llama-cpp
   ```
