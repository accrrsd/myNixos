#!/usr/bin/env bash
# usage example: ./flake-update.sh [pc-name] [package1 package2 ...] (optional)
# if you need update packages only - you can use "" as first argument. ./flake-update.sh "" [package1 package2]

set -euo pipefail

clear

CONFIG_ROOT="${CONFIG_ROOT:-$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || echo /nixos-config)}"
TARGET_HOST="${1:-${HOSTNAME:-}}"

if [ $# -gt 0 ]; then
    shift
fi

notify() {
    local urgency="$1"
    local title="$2"
    local body="$3"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u "$urgency" "$title" "$body" || true
    fi
}

on_exit() {
    local exit_code=$?
    if [ "$exit_code" -eq 0 ]; then
        notify "normal" "Flake Update" "Update completed successfully for '${TARGET_HOST}'"
    else
        notify "critical" "Flake Update" "Update failed for '${TARGET_HOST}' (exit code: ${exit_code})"
    fi
}
trap on_exit EXIT

if [[ -z "$TARGET_HOST" ]]; then
    echo "[!] Error: HOSTNAME is not set. Pass as argument or export it." >&2
    exit 1
fi

FLAKE_DIR="${CONFIG_ROOT}/systems/${TARGET_HOST}/flake"

if [ $# -gt 0 ]; then
    echo "Updating specific inputs inside ${TARGET_HOST}: $*"
    nix flake update --flake "${FLAKE_DIR}" "$@"
else
    echo "Updating all inputs inside ${TARGET_HOST}..."
    nix flake update --flake "${FLAKE_DIR}"
fi