{ pkgs, ... }:
{
  home.packages = with pkgs; [
    nodejs
    (python3.withPackages (
      ps: with ps; [
        # pip - maybe not needed, because imperative stuff.
        requests
        numpy
      ]
    ))
    # jdk # to fix java app (like minecraft) with alsoft err, pass java args with -Dorg.lwjgl.openal.libname=/usr/lib/libopenal.so (you can find lib with nix-index, use nix-locate, then await, then nix-locate libopenal.so)
  ];
}