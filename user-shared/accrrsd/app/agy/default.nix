# Installs the `dagy` / `bagy` wrappers on PATH via writeShellScriptBin
# (home.packages -> /nix/store, linked into ~/.nix-profile/bin).
#
# - `dagy`: runs the Antigravity CLI inside a one-off Docker container sharing
#   the agy-proxy network namespace (MagicDNS DoH + AmneziaWG + 3proxy).
# - `bagy`: runs the same CLI inside the `antigravity` distrobox (host network,
#   full system access) — for AI swarms and system-level tooling.
#
# A bare `agy` IS on PATH as well: nixpkgs' antigravity-cli, rebuilt with the
# eligibility patch (location gate off) baked in at build time — Antigravity is
# unavailable in Russia without it — and wrapped to route through sing-box
# (127.0.0.1:20171) by default, same knobs as bagy (AGY_NO_PROXY=1 bypasses,
# AGY_PROXY_URL/AGY_PROXY_PORT override the endpoint). The dagy/bagy wrappers
# keep using their own checkout binary (content/agy-bin/agy) and are unaffected.
#
# The wrappers need the docker-antigravity checkout (agy binary + images);
# adjust `contentDir` below if that checkout moves, or export AGY_CONTENT_DIR.
#
# Python note: this module deliberately ships NO python of its own. The
# agent's toolchain (interpreter with pip/requests/numpy/rich, plus uv and
# ruff) lives in user-modules/utils/code-libs.nix, the profile's single
# owner of bin/python3 — adding a second python3 to home.packages here would
# fail the whole build (home-manager links home.packages with buildEnv, which
# rejects duplicate subpaths). See the readme's "Python for the agent".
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

  # --- eligibility-patched `agy` (the bare CLI on PATH) --------------------
  # Antigravity gates itself by location; the upstream eligibility patcher
  # (eligbility-patcher/manager.py, vendored from the release) turns that
  # screen off inside the binary. The patcher writes IN PLACE, which can never
  # work against /nix/store (immutable by design: root-owned, read-only) — so
  # instead of patching the store, we rebuild the package: postInstall copies
  # the installed binary to a scratch dir, patches the copy, and installs it
  # back over $out/bin/agy. The result is an ordinary store path: no manual
  # steps, survives GC, and a nixpkgs bump just re-runs the patcher (it fails
  # loudly with "gate signature not found" if a new version is unsupported).
  eligibilityPatcher = ./eligbility-patcher/manager.py;

  antigravity-cli-patched =
    pkgs.unstable.antigravity-cli.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.python3 ];
      postInstall = (old.postInstall or "") + ''
        work="$(mktemp -d)"
        cp "$out/bin/agy" "$work/agy"
        chmod u+w "$work/agy"
        python3 ${eligibilityPatcher} patch cli --path-cli "$work/agy"
        install -m755 "$work/agy" "$out/bin/agy"
        rm -rf "$work"
      '';
    });

  # Native `agy`: the patched binary + sing-box proxy routing — the same idea
  # as agy-box.sh (bagy) minus the distrobox. sing-box's HTTP inbound resolves
  # Google/Antigravity domains via MagicDNS DoH (what the server-side
  # eligibility check requires) and passes everything else through direct.
  agy = pkgs.writeShellScriptBin "agy" ''
    if [ "''${AGY_NO_PROXY:-0}" != "1" ]; then
      AGY_PROXY_URL="''${AGY_PROXY_URL:-http://127.0.0.1:''${AGY_PROXY_PORT:-20171}}"
      export HTTP_PROXY="$AGY_PROXY_URL"
      export HTTPS_PROXY="$AGY_PROXY_URL"
    fi
    exec "${antigravity-cli-patched}/bin/agy" "$@"
  '';
in
{
  home.packages = [
    (mkShim "dagy" container)
    (mkShim "bagy" box)
    agy # native CLI: eligibility-patched + sing-box proxy by default
    # No python here on purpose — the agent's python/uv/ruff come from
    # user-modules/utils/code-libs.nix (the profile's single bin/python3;
    # see the note at the top of this file).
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
