# Standalone PolyStrata flake (decoupled from system/home-manager rebuilds).
#
# Upstream PolyStrata ships a prebuilt bundle (`polystrata-linux-x86_64.tar.gz`)
# with a bundled Python runtime, terminal CLI/TUI, and engine launcher.
# It is wrapped in an FHS environment so its bundled Python runtime and any
# downloaded prebuilt CUDA engines run cleanly on NixOS.
#
# Install (from the repo root, or pass the full path to flake-modules/polystrata):
#   nix profile install ./flake-modules/polystrata
#
# Run temporarily without installing:
#   nix run ./flake-modules/polystrata -- --help
#
# List, upgrade, and remove:
#   nix profile list
#   cd ./flake-modules/polystrata && nix flake lock --update-input nixpkgs
#   nix profile upgrade polystrata
#   nix profile remove polystrata
#
# Notes:
#   - Remember to update `version` and `polystrataSrc.hash` together when bumping.
{
  description = "PolyStrata Terminal CLI/TUI and local AI inference runtime (FHS), pinned separately from the system config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      version = "0.2.20-poly.20";

      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
        };
      };

      polystrataSrc = pkgs.fetchzip {
        url = "https://github.com/simplexai-labs/PolyStrata/releases/download/v${version}/polystrata-linux-x86_64.tar.gz";
        stripRoot = false;
        hash = "sha256-dlmWCCouPGmTFKKUppa1E5j/YXVr2v94Au4EmvL/3j4=";
      };

      polystrata = pkgs.buildFHSEnv {
        name = "polystrata";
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
        runScript = pkgs.writeShellScript "polystrata" ''
          exec ${polystrataSrc}/bin/polystrata "$@"
        '';
        meta = with pkgs.lib; {
          description = "PolyStrata local AI inference platform and CLI/TUI in an FHS environment";
          homepage = "https://github.com/simplexai-labs/PolyStrata";
          license = licenses.mit;
          platforms = [ "x86_64-linux" ];
          mainProgram = "polystrata";
        };
      };
    in
    {
      packages.${system} = {
        inherit polystrata;
        default = polystrata;
      };
    };
}
