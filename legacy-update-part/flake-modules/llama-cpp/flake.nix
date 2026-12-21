{
  description = "llama.cpp with CUDA support, pinned separately from the system config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.cudaCapabilities = [ "8.6" ]; # RTX 3070 Ti (Ampere, sm_86)
      };
    in
    {
      packages.${system}.default =
        (pkgs.llama-cpp.override { cudaSupport = true; }).overrideAttrs (_: {
          doCheck = false;
        });
    };
}