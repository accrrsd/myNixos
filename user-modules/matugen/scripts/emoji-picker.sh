#!/usr/bin/env bash
set -euo pipefail

if ags request emoji 2>/dev/null; then
    exit 0
fi

# Path is baked in at build time (see default.nix) so the fallback works
# no matter how the script is invoked (PATH symlink, store path, profile).
EMOJI_LIST="@emojiList@"

if [[ ! -f "$EMOJI_LIST" ]]; then
    echo "Err: Emoji list not found at '$EMOJI_LIST'" >&2
    exit 1
fi

selected="$(cut -f1,2 "$EMOJI_LIST" | sed 's/\t/  /' | rofi -dmenu -i -p "Emoji" || true)"
[[ -n "$selected" ]] || exit 0

emoji="${selected%% *}"
[[ -n "$emoji" ]] || exit 0

printf '%s' "$emoji" | wl-copy