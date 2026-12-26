{
  description = "AI tools pinned separately from the system config: PyTorch (Python 3.12) and llama.cpp (CUDA)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";

      # Torch pkgs intentionally omit config.cudaCapabilities: this keeps the
      # torch derivation hash identical to the system's torch build, so
      # already-built outputs are reused from the binary cache.
      pkgsTorch = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      # llama.cpp pkgs pin CUDA capabilities to the RTX 3070 Ti (Ampere, sm_86)
      # to avoid the ~1h all-architecture CUDA build. llama-cpp is not unfree,
      # so allowUnfree is not needed here.
      pkgsLlama = import nixpkgs {
        inherit system;
        config.cudaCapabilities = [ "8.6" ];
      };
    in
    {
      packages.${system} = {
        torch = pkgsTorch.python312Packages.torch;

        llama-cpp =
          (pkgsLlama.llama-cpp.override { cudaSupport = true; }).overrideAttrs (_: {
            doCheck = false;
          });
      };
    };
}
