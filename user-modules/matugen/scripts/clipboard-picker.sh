#!/usr/bin/env bash
set -euo pipefail

if ags request clipboard 2>/dev/null; then
    exit 0
fi

selected="$(cliphist list | rofi -dmenu || true)"
[[ -n "$selected" ]] || exit 0

printf '%s\n' "$selected" | cliphist decode | wl-copy
