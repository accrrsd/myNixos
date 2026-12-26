#!/usr/bin/env bash
set -euo pipefail

SCHEME_NAME="${1:-content}"
MODE="${2:-dark}"

if [[ "$MODE" != "dark" && "$MODE" != "light" ]]; then
    echo "Err: Second arg (mode) must be 'light' or 'dark'. Get: '$MODE'" >&2
    exit 1
fi

if ags request wallpaper "$SCHEME_NAME" "$MODE" 2>/dev/null; then
    exit 0
fi

DEFAULT_WALLPAPER_DIR="@defaultWallpaperDir@"

wall_dirs=(
    "${WALLPAPER_DIR:-$DEFAULT_WALLPAPER_DIR}"
    "$HOME/Pictures/Wallpapers"
)

existing_dirs=()
for wall_dir in "${wall_dirs[@]}"; do
    [[ -d "$wall_dir" ]] && existing_dirs+=("$wall_dir")
done

if [[ ${#existing_dirs[@]} -eq 0 ]]; then
    echo "Err: No wallpaper directories found." >&2
    exit 1
fi

cacheDir="$HOME/.cache/wallpapers/"
monitor_res=250
rofi_theme="$HOME/.config/rofi/wall_select.rasi"

mkdir -p "$cacheDir"

has_magick=false
if command -v magick >/dev/null 2>&1; then
    has_magick=true
fi

get_thumbnail() {
    local full_path="$1"
    local hash
    hash="$(printf '%s' "$full_path" | sha256sum | cut -c1-12)"
    echo "$cacheDir/$hash.png"
}

if "$has_magick"; then
    for wall_dir in "${existing_dirs[@]}"; do
        find "$wall_dir" -maxdepth 1 -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) -print0 | while IFS= read -r -d '' imagen; do
            thumbnail="$(get_thumbnail "$imagen")"
            if [ ! -f "$thumbnail" ]; then
                magick "$imagen" -strip -thumbnail "${monitor_res}x${monitor_res}^" -gravity center -extent "${monitor_res}x${monitor_res}" "$thumbnail"
            fi
        done
    done
fi

if "$has_magick"; then
    wall_selection=$(find "${existing_dirs[@]}" -maxdepth 1 -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) -print0 | while IFS= read -r -d '' imagen; do
        thumbnail="$(get_thumbnail "$imagen")"
        printf "%s\x00icon\x1f%s\n" "$imagen" "$thumbnail"
    done | shuf | rofi -wayland -dmenu -theme "$rofi_theme" -theme-str "element-icon{size:${monitor_res}px;border-radius:0px;}" || true)
else
    wall_selection=$(find "${existing_dirs[@]}" -maxdepth 1 -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) -print0 | while IFS= read -r -d '' imagen; do
        printf "%s\n" "$imagen"
    done | shuf | rofi -wayland -dmenu -theme "$rofi_theme" || true)
fi

[[ -n "$wall_selection" ]] || exit 1

awww img "$wall_selection" --transition-step 10 --transition-fps 30 --transition-type any &
awww_pid=$!
matugen image "$wall_selection" -m "$MODE" --source-color-index 0 -t "scheme-$SCHEME_NAME"
wait "$awww_pid" || true

# Possible schemes (without scheme- prefix)
# tonal-spot  - Default Material You palette. Balanced and soft.
# fidelity    - Matches the source color as closely as possible.
# content     - Optimized for content-based colors, natural look.
# expressive  - High contrast, vibrant, and bold accent colors.
# fruit-salad - High saturation and diverse "playful" color mix.
# rainbow     - Vivid colors with minimal neutral/gray tones.
# neutral     - Desaturated, grayscale-heavy, minimalist palette.
# monochrome  - Shades of a single color for a clean, uniform look.
