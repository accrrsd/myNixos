#!/usr/bin/env bash
# usage: ./home-switch.sh [hostname]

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
  "source": "home-switch",
  "host": "$(hostname)",
  "status": "${status}",
  "exit_code": ${exit_code}
}
EOF
}

on_exit() {
    local exit_code=$?
    if [[ "$exit_code" -eq 0 ]]; then
        notify "normal" "Home Manager" "Switch completed successfully for '${TARGET_HOST}'"
    else
        notify "critical" "Home Manager" "Switch failed for '${TARGET_HOST}' (exit code: ${exit_code})"
    fi
    emit_rebuild_signal "$exit_code"
}
trap on_exit EXIT

if [[ -z "$TARGET_HOST" ]]; then
    echo "[!] Error: HOSTNAME is not set. Pass as argument or export it." >&2
    exit 1
fi

if ! command -v home-manager &> /dev/null; then
    echo "[!] Error: home-manager command not found in PATH." >&2
    exit 1
fi

if [[ ! -d "$FLAKE_DIR" ]]; then
    echo "[!] Error: Flake directory not found: $FLAKE_DIR" >&2
    exit 1
fi

echo "=== Applying home-manager for '$TARGET_HOST' ==="
home-manager switch --flake "$FLAKE_DIR" -b hm-backup

# echo "=== Cleaning old generations (keeping 7 days) ==="
# home-manager expire-generations --keep 7d
