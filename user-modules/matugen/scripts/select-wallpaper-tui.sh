#!/usr/bin/env bash
set -euo pipefail

SOURCE_FLAG=""
case "${1:-}" in
    --awww-only|--WE-only)
        SOURCE_FLAG="$1"
        ;;
    -h|--help)
        cat <<'EOF'
Usage: select-wallpaper-tui [--awww-only | --WE-only]

Interactive terminal picker for wallpapers (awww / Wallpaper Engine)
with Matugen color-scheme and mode selection.
EOF
        exit 0
        ;;
    "")
        ;;
    *)
        echo "Err: Unknown option '$1'" >&2
        exit 1
        ;;
esac

if [[ -z "$SOURCE_FLAG" ]]; then
    source_choice=$(printf '%s\n' \
        "awww (static images)" \
        "WE (Wallpaper Engine)" \
        "all" \
        | fzf --prompt="Source > " --height=40% --layout=reverse --border || true)
    [[ -n "$source_choice" ]] || exit 0
    case "$source_choice" in
        awww*) SOURCE_FLAG="--awww-only" ;;
        WE*)   SOURCE_FLAG="--WE-only" ;;
        all)   SOURCE_FLAG="" ;;
    esac
fi

if [[ -n "$SOURCE_FLAG" ]]; then
    list_cmd=(select-wallpaper "$SOURCE_FLAG" --show-list)
else
    list_cmd=(select-wallpaper --show-list)
fi

# shellcheck disable=SC2016
selection=$("${list_cmd[@]}" | fzf \
    --prompt="Wallpaper > " \
    --height=80% \
    --layout=reverse \
    --border \
    --preview-window="right:50%:wrap" \
    --preview='
        item={}
        img=""
        if [[ -d "$item" ]]; then
            for candidate in "$item/preview.jpg" "$item/preview.png" "$item/preview.jpeg"; do
                if [[ -f "$candidate" ]]; then
                    img="$candidate"
                    break
                fi
            done
        elif [[ -f "$item" ]]; then
            img="$item"
        fi
        if [[ -n "$img" ]]; then
            chafa --size="${FZF_PREVIEW_COLUMNS}x${FZF_PREVIEW_LINES}" --animate=off "$img"
        else
            echo "No preview available for: $item"
        fi
    ' || true)
[[ -n "$selection" ]] || exit 0

scheme=$(printf '%s\n' \
    "content" \
    "tonal-spot" \
    "fidelity" \
    "expressive" \
    "fruit-salad" \
    "rainbow" \
    "neutral" \
    "monochrome" \
    | fzf --prompt="Color scheme > " --height=40% --layout=reverse --border || true)
[[ -n "$scheme" ]] || exit 0

mode=$(printf '%s\n' \
    "dark" \
    "light" \
    | fzf --prompt="Mode > " --height=40% --layout=reverse --border || true)
[[ -n "$mode" ]] || exit 0

if [[ -d "$selection" ]]; then
    pkill -f '[l]inux-wallpaperengine' 2>/dev/null || true
    setsid linux-wallpaperengine --scaling fill "$selection" >/dev/null 2>&1 &

    preview=""
    for candidate in "$selection/preview.jpg" "$selection/preview.png" "$selection/preview.jpeg"; do
        if [[ -f "$candidate" ]]; then
            preview="$candidate"
            break
        fi
    done

    if [[ -n "$preview" ]]; then
        matugen image "$preview" -m "$mode" --source-color-index 0 -t "scheme-$scheme"
        echo "Started WE: $selection (matugen from $preview, scheme-$scheme, $mode)"
    else
        echo "Started WE: $selection (no preview image found for matugen)"
    fi
    exit 0
fi

awww img "$selection" --transition-step 10 --transition-fps 30 --transition-type any &
awww_pid=$!
matugen image "$selection" -m "$mode" --source-color-index 0 -t "scheme-$scheme"
wait "$awww_pid" || true

echo "Applied: $selection (scheme-$scheme, $mode)"
