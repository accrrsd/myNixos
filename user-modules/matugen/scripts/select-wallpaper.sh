#!/usr/bin/env bash
set -euo pipefail

SCHEME_NAME="content"
MODE="dark"
SOURCE_MODE="all"   # all | awww | we
SHOW_LIST=false
POSITIONAL=()

usage() {
    cat <<'EOF'
Usage: select-wallpaper [OPTIONS] [SCHEME] [MODE]

Options:
  --awww-only   Use only static image wallpapers (awww)
  --WE-only     Use only Wallpaper Engine wallpapers (linux-wallpaperengine)
  --show-list   Print matching wallpapers to stdout and exit (no ags/rofi)
  -h, --help    Show this help message

Arguments:
  SCHEME        Matugen scheme (default: content)
                tonal-spot, fidelity, content, expressive,
                fruit-salad, rainbow, neutral, monochrome
  MODE          Theme mode: dark or light (default: dark)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --awww-only)
            SOURCE_MODE="awww"
            shift
            ;;
        --WE-only)
            SOURCE_MODE="we"
            shift
            ;;
        --show-list)
            SHOW_LIST=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            POSITIONAL+=("$@")
            break
            ;;
        -*)
            echo "Err: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
        *)
            POSITIONAL+=("$1")
            shift
            ;;
    esac
done

[[ ${#POSITIONAL[@]} -ge 1 ]] && SCHEME_NAME="${POSITIONAL[0]}"
[[ ${#POSITIONAL[@]} -ge 2 ]] && MODE="${POSITIONAL[1]}"

if [[ "$MODE" != "dark" && "$MODE" != "light" ]]; then
    echo "Err: Mode must be 'light' or 'dark'. Got: '$MODE'" >&2
    exit 1
fi

# Delegate to AGS only in default interactive mode (no special flags)
if [[ "$SOURCE_MODE" == "all" && "$SHOW_LIST" == false ]]; then
    if ags request wallpaper "$SCHEME_NAME" "$MODE" 2>/dev/null; then
        exit 0
    fi
fi

DEFAULT_WALLPAPER_DIR="@defaultWallpaperDir@"
WE_DIR="$HOME/.local/share/Steam/steamapps/workshop/content/431960"

wall_dirs=(
    "${WALLPAPER_DIR:-$DEFAULT_WALLPAPER_DIR}"
    "$HOME/Pictures/Wallpapers"
)

existing_dirs=()
for wall_dir in "${wall_dirs[@]}"; do
    [[ -d "$wall_dir" ]] && existing_dirs+=("$wall_dir")
done

list_awww_wallpapers() {
    [[ ${#existing_dirs[@]} -gt 0 ]] || return 0
    find "${existing_dirs[@]}" -maxdepth 1 -type f \
        \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \)
}

list_we_wallpapers() {
    [[ -d "$WE_DIR" ]] || return 0
    find "$WE_DIR" -mindepth 1 -maxdepth 1 -type d
}

collect_wallpapers() {
    case "$SOURCE_MODE" in
        awww)
            list_awww_wallpapers
            ;;
        we)
            list_we_wallpapers
            ;;
        all)
            list_awww_wallpapers
            list_we_wallpapers
            ;;
    esac
}

if [[ "$SHOW_LIST" == true ]]; then
    collect_wallpapers | sort
    exit 0
fi

# In interactive mode without AGS, check that we have at least one source
if [[ "$SOURCE_MODE" == "awww" && ${#existing_dirs[@]} -eq 0 ]]; then
    echo "Err: No static wallpaper directories found." >&2
    exit 1
fi
if [[ "$SOURCE_MODE" == "we" && ! -d "$WE_DIR" ]]; then
    echo "Err: Wallpaper Engine directory not found: $WE_DIR" >&2
    exit 1
fi

# Fallback to static picker via rofi (or WE ids via rofi)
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

if [[ "$SOURCE_MODE" == "we" ]]; then
    selection=$(list_we_wallpapers | sort | rofi -wayland -dmenu -p "WE Wallpaper" || true)
    [[ -n "$selection" ]] || exit 1
    pkill -f '[l]inux-wallpaperengine' 2>/dev/null || true
    setsid linux-wallpaperengine --scaling fill "$selection" >/dev/null 2>&1 &
    for candidate in "$selection/preview.jpg" "$selection/preview.png" "$selection/preview.jpeg"; do
        if [[ -f "$candidate" ]]; then
            matugen image "$candidate" -m "$MODE" --source-color-index 0 -t "scheme-$SCHEME_NAME"
            break
        fi
    done
    exit 0
fi

if [[ "$SOURCE_MODE" == "all" && ${#existing_dirs[@]} -eq 0 ]]; then
    echo "Err: No wallpaper directories found." >&2
    exit 1
fi

if "$has_magick"; then
    list_awww_wallpapers | while IFS= read -r imagen; do
        thumbnail="$(get_thumbnail "$imagen")"
        if [ ! -f "$thumbnail" ]; then
            magick "$imagen" -strip -thumbnail "${monitor_res}x${monitor_res}^" -gravity center -extent "${monitor_res}x${monitor_res}" "$thumbnail"
        fi
    done

    wall_selection=$(list_awww_wallpapers | while IFS= read -r imagen; do
        thumbnail="$(get_thumbnail "$imagen")"
        printf "%s\x00icon\x1f%s\n" "$imagen" "$thumbnail"
    done | shuf | rofi -wayland -dmenu -theme "$rofi_theme" -theme-str "element-icon{size:${monitor_res}px;border-radius:0px;}" || true)
else
    wall_selection=$(list_awww_wallpapers | shuf | rofi -wayland -dmenu -theme "$rofi_theme" || true)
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
