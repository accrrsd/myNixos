#!/usr/bin/env bash
# smart-rebuild.sh — rebuild the NixOS config for the current host.
#
# Usage:
#   nrebuild                    # rebuild using the host from $HOSTNAME
#   nrebuild some-host          # rebuild for a specific host
#   CONFIG_ROOT=/path nrebuild  # explicitly point at a config root
#
# How the config root (CONFIG_ROOT) is chosen:
#   1. If the CONFIG_ROOT environment variable is set, use it.
#   2. Otherwise ask git: `git rev-parse --show-toplevel` in the current
#      directory. So run nrebuild FROM the directory of the repo/worktree
#      you want to build — the config (including uncommitted changes) will
#      be taken from there.
#   3. If the current directory is not inside a git repo, fall back to
#      /nixos-config (the main worktree, branch main).
#
# Notes:
#   - Running from a directory outside any repo silently builds
#     /nixos-config (main) instead of your worktree — watch the
#     "[i] Config root:" line to see what is being built.
#   - Nix copies the flake from the working tree, so uncommitted changes
#     are included; files not tracked by git may be missed — stage them.
#
# usage: ./smart-rebuild.sh [hostname]

set -euo pipefail

clear

CONFIG_ROOT="${CONFIG_ROOT:-$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || echo /nixos-config)}"
TARGET_HOST="${1:-${HOSTNAME:-}}"
HOST_DIR="$CONFIG_ROOT/systems/$TARGET_HOST"
FLAKE_DIR="$HOST_DIR/flake"

notify() {
    local urgency="$1"
    local title="$2"
    local body="$3"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u "$urgency" "$title" "$body" || true
    fi
}

emit_rebuild_signal() {
    local exit_code="${1:-0}"
    local status="failure"
    if [[ "$exit_code" -eq 0 ]]; then
        status="success"
    fi

    local signal_dir="$HOME/.cache/rebuild-signal"
    mkdir -p "$signal_dir"
    local signal_file="$signal_dir/signal.json"

    cat > "$signal_file" <<EOF
{
  "time": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "source": "smart-rebuild",
  "host": "$(hostname)",
  "status": "${status}",
  "exit_code": ${exit_code}
}
EOF
}

on_exit() {
    local exit_code=$?
    if [[ "$exit_code" -eq 0 ]]; then
        notify "normal" "NixOS Rebuild" "Rebuild completed successfully for '${TARGET_HOST}'"
    else
        notify "critical" "NixOS Rebuild" "Rebuild failed for '${TARGET_HOST}' (exit code: ${exit_code})"
    fi
    emit_rebuild_signal "$exit_code"
}
trap on_exit EXIT

if [[ -z "$TARGET_HOST" ]]; then
    echo "[!] Error: HOSTNAME is not set. Pass as argument or export it." >&2
    exit 1
fi

if [[ ! -d "$FLAKE_DIR" ]]; then
    echo "[!] Error: Flake directory not found: $FLAKE_DIR" >&2
    exit 1
fi

echo "[i] Config root: $CONFIG_ROOT"
echo "=== Rebuilding NixOS for '$TARGET_HOST' ==="
sudo nixos-rebuild switch --flake "$FLAKE_DIR#$TARGET_HOST"

echo "[✓] Rebuild completed successfully"
