{ pkgs, ... }:
{
  home.packages = with pkgs; [
    nodejs
    # The profile's ONLY package providing bin/python3: home-manager links
    # home.packages with buildEnv, which fails the whole build when two paths
    # ship the same subpath, so a user profile can carry exactly one python3.
    # Add libraries HERE — never add a second python package elsewhere (the
    # agy module deliberately ships none of its own; see
    # user-shared/accrrsd/app/agy/default.nix).
    (python3.withPackages (
      ps: with ps; [
        pip # base nixpkgs interpreter has no pip module at all
        requests
        numpy
        rich # nicer terminal output
      ]
    ))
    uv # venv/package manager — the smoothest `pip install` story on NixOS
    # (the store is read-only, so a bare `pip install` fails by design: use
    # `uv pip install` inside a `uv venv`, or `python3 -m venv .venv`)
    ruff # linter/formatter
    # jdk # to fix java app (like minecraft) with alsoft err, pass java args with -Dorg.lwjgl.openal.libname=/usr/lib/libopenal.so (you can find lib with nix-index, use nix-locate, then await, then nix-locate libopenal.so)
  ];
}