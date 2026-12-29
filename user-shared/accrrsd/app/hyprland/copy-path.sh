#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 ]]; then
  exit 0
fi

out="$1"
shift
for f in "$@"; do
  out+=$'\n'"$f"
done

# Use explicit UTF-8 plain text MIME type and redirect stdout/stderr so Thunar
# does not block on pipes inherited by wl-copy's background clipboard daemon.
printf '%s' "$out" | wl-copy --type 'text/plain;charset=utf-8' >/dev/null 2>&1
