# Installs the `dagy` / `bagy` wrappers on PATH via writeShellScriptBin
# (home.packages -> /nix/store, linked into ~/.nix-profile/bin).
#
# - `dagy`: runs the Antigravity CLI inside a one-off Docker container sharing
#   the agy-proxy network namespace (MagicDNS DoH + AmneziaWG + 3proxy).
# - `bagy`: runs the same CLI inside the `antigravity` distrobox (host network,
#   full system access) — for AI swarms and system-level tooling.
#
# There is deliberately NO bare `agy` command on PATH: the agy binary is only
# reached THROUGH these two wrappers (each execs it by absolute path, or inside
# its container/distrobox), so dropping `agy` cannot break bagy/dagy or the
# distrobox. A future flake-based system-wide `agy` can be added later.
#
# The wrappers need the docker-antigravity checkout (agy binary + images);
# adjust `contentDir` below if that checkout moves, or export AGY_CONTENT_DIR.
{ pkgs, lib, ... }:
let
  contentDir = "/mnt/hdd1/0_Armamentarium/1_docker_agy/content";

  # Wrap a checkout script into a store package, respecting user-provided AGY_CONTENT_DIR.
  mkShim = name: script:
    pkgs.writeShellScriptBin name ''
      export AGY_CONTENT_DIR="''${AGY_CONTENT_DIR:-${contentDir}}"
      exec "${script}" "$@"
    '';

  container = ./agy-container.sh;
  box = ./agy-box.sh;
in
{
  home.packages = [
    (mkShim "dagy" container)
    (mkShim "bagy" box)
  ];

  # Keep ~/.local/bin visible too (user tools kept there by hand); envExtra
  # lands in HM's .zshrc/.zshenv, which is what kitty's zsh actually reads
  # (~/.zshrc is bypassed because ZDOTDIR points at ~/.config/zsh).
  programs.zsh.envExtra = ''
    if [ -d "$HOME/.local/bin" ]; then
      case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *) export PATH="$HOME/.local/bin:$PATH" ;;
      esac
    fi
  '';
}
