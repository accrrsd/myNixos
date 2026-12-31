# Standalone Strata flake (decoupled from system/home-manager rebuilds).
#
# Upstream Strata ships two separate things:
#   1. `strata` (default) — the prebuilt Terminal CLI/TUI (`strata-control`),
#      wrapped in an FHS environment so its bundled Python runtime and any
#      downloaded prebuilt CUDA engines run cleanly on NixOS.
#      Supports both interactive TUI (`strata launch`) and headless mode
#      (`strata launch --no-tui`).
#   2. `strata-engine` — the low-level C++/CUDA inference engine compiled from
#      source (`engine/`), pinned to `cudaCapabilities = [ "8.6" ]` (RTX 3070 Ti).
#      Installed as `strata-engine` so it does not collide with `strata` in
#      `~/.nix-profile/bin`. It has no TUI, no `--no-tui` flag, and no model
#      downloader; it expects an already prepared `--pack DIR`.
#
# Install (from the repo root, or pass the full path to flake-modules/strata):
#   nix profile install ./flake-modules/strata          # installs `strata` (CLI/TUI)
#   nix profile install ./flake-modules/strata#strata-engine
#
# Run temporarily without installing:
#   nix run ./flake-modules/strata -- launch
#   nix run ./flake-modules/strata -- launch --no-tui
#   nix run ./flake-modules/strata#strata-engine -- --help
#
# List, upgrade, and remove:
#   nix profile list
#   cd ./flake-modules/strata && nix flake lock --update-input nixpkgs
#   nix profile upgrade <entry-name>
#   nix profile remove <entry-name>
#
# Notes:
#   - Change `cudaCapabilities` below if using a different GPU, then reinstall `strata-engine`.
#   - Remember to update the `src` hashes after bumping `version`.
{
  description = "Strata Terminal CLI/TUI (default) and low-level CUDA engine (strata-engine), pinned separately from the system config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      version = "0.2.47";

      # Pin CUDA capabilities to the RTX 3070 Ti (Ampere, sm_86) to avoid
      # compiling kernels for unrelated GPU architectures.
      # allowUnfree is required for NVIDIA CUDA toolkit packages.
      cudaCapabilities = [ "8.6" ];

      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
          inherit cudaCapabilities;
        };
      };

      cudaArch = builtins.concatStringsSep ";" (
        map (c: builtins.replaceStrings [ "." ] [ "" ] c) cudaCapabilities
      );

      strataControlSrc = pkgs.fetchzip {
        url = "https://github.com/Niko1221/Strata/releases/download/v${version}/strata-control-0.1.99-linux-x86_64.tar.gz";
        stripRoot = false;
        hash = "sha256-TvBGnqWeKWHttXEzPzUPcAL/+Xfq74zrhc3lwmqy6Ng=";
      };

      # Default package: prebuilt Strata Terminal CLI/TUI (`strata-control`)
      # wrapped in `buildFHSEnv` so both its bundled Python runtime and any
      # prebuilt CUDA engines downloaded by `strata launch` / `strata update`
      # work cleanly on NixOS.
      strata = pkgs.buildFHSEnv {
        name = "strata";
        targetPkgs = p: with p; [
          stdenv.cc.cc.lib
          zlib
          openssl
          curl
          cacert
          libffi
          ncurses
          bzip2
          xz
          sqlite
          expat
          libxcrypt-legacy
          cudaPackages.cuda_cudart
          cudaPackages.libcublas
        ];
        profile = ''
          export LD_LIBRARY_PATH="/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
        '';
        runScript = pkgs.writeShellScript "strata" ''
          exec ${strataControlSrc}/bin/strata "$@"
        '';
        meta = with pkgs.lib; {
          description = "Strata Terminal CLI/TUI (strata-control) in an FHS environment";
          homepage = "https://github.com/Niko1221/Strata";
          license = licenses.mit;
          platforms = [ "x86_64-linux" ];
          mainProgram = "strata";
        };
      };

      # Optional low-level C++/CUDA inference engine built from source.
      # Useful only if you want a pure Nix-built engine binary (`strata-engine`)
      # instead of letting `strata` download prebuilt CUDA engines.
      strata-engine = pkgs.cudaPackages.backendStdenv.mkDerivation rec {
        pname = "strata-engine";
        inherit version;

        src = pkgs.fetchFromGitHub {
          owner = "Niko1221";
          repo = "Strata";
          tag = "v${version}";
          hash = "sha256-g9Fy//E3fYfYg+AY5jNVuidp3RMxwwKBeghtFmauL9w=";
        };

        sourceRoot = "${src.name}/engine";

        nativeBuildInputs = with pkgs; [
          cmake
          ninja
          pkg-config
          python3
          cudaPackages.cuda_nvcc
        ];

        buildInputs = with pkgs.cudaPackages; [
          cuda_cudart
          cccl
          libcublas
          nvtx
        ];

        cmakeFlags = [
          "-DCMAKE_BUILD_TYPE=Release"
          "-DSTRATA_ENABLE_CUDA=ON"
          "-DCMAKE_CUDA_ARCHITECTURES=${cudaArch}"
          "-DSTRATA_BUILD_TESTS=OFF"
        ];

        cmakeBuildFlags = [
          "--target"
          "strata"
        ];

        # Skip tests in the build sandbox (no GPU available).
        doCheck = false;

        # Upstream engine/CMakeLists.txt has no install() rule, so install the
        # built binary manually as `strata-engine` to avoid colliding with `strata`.
        installPhase = ''
          runHook preInstall
          install -Dm755 strata "$out/bin/strata-engine"
          runHook postInstall
        '';

        meta = with pkgs.lib; {
          description = "Strata low-level LLM inference engine (CUDA source build)";
          homepage = "https://github.com/Niko1221/Strata";
          license = licenses.mit;
          platforms = [ "x86_64-linux" ];
          mainProgram = "strata-engine";
        };
      };
    in
    {
      packages.${system} = {
        inherit strata strata-engine;
        default = strata;
      };
    };
}
