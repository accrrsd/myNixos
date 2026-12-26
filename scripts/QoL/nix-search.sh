#!/usr/bin/env bash
# Resolves the absolute path of an executable to its real location in the Nix Store.
# Bypasses symlinks to show exactly which package version is currently being used.

set -euo pipefail

if [ $# -lt 1 ] || [ -z "${1:-}" ]; then
    echo "Usage: nsearch <executable_name>" >&2
    exit 1
fi

TARGET="$(command -v "$1" 2>/dev/null || true)"

if [ -z "$TARGET" ]; then
    echo "Error: '$1' not found in PATH" >&2
    exit 1
fi

readlink -f "$TARGET"
