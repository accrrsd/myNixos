#!/usr/bin/env bash
set -euo pipefail

current_tmp=""
# SC2329 is a shellcheck false positive here: cleanup is invoked via the trap
# below, but 0.11.0 still reports "never invoked" when the script contains an
# explicit `exit` command.
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "$current_tmp" && -d "$current_tmp" ]]; then
    rm -rf -- "$current_tmp"
  fi
}
trap cleanup EXIT

strip_archive_ext() {
  local name="$1"
  local lower="${name,,}"
  local ext
  for ext in \
    .tar.gz .tar.bz2 .tar.xz .tar.zst \
    .tgz .tbz2 .txz .tzst \
    .zip .tar .7z .rar .gz .bz2 .xz .zst; do
    if [[ "$lower" == *"$ext" ]]; then
      printf '%s\n' "${name:0:${#name}-${#ext}}"
      return 0
    fi
  done
  printf '%s\n' "$name"
}

unique_path() {
  local dir="$1"
  local name="$2"
  local candidate="$dir/$name"
  local i=2
  while [[ -e "$candidate" || -L "$candidate" ]]; do
    candidate="$dir/$name ($i)"
    i=$((i + 1))
  done
  printf '%s\n' "$candidate"
}

status=0

for archive in "$@"; do
  if [[ ! -f "$archive" ]]; then
    printf 'Skipping non-file: %s\n' "$archive" >&2
    status=1
    continue
  fi

  dir="$(dirname -- "$archive")"
  filename="$(basename -- "$archive")"
  base="$(strip_archive_ext "$filename")"

  if [[ -z "$base" ]]; then
    base="${filename#.}"
  fi
  if [[ -z "$base" || "$base" == "$filename" ]]; then
    base="${filename}-extracted"
  fi

  current_tmp="$(mktemp -d -p "$dir" ".extract-XXXXXX")"

  if ! ouch decompress -y --dir "$current_tmp" "$archive"; then
    printf 'Failed to extract: %s\n' "$archive" >&2
    rm -rf -- "$current_tmp"
    current_tmp=""
    status=1
    continue
  fi

  shopt -s dotglob nullglob
  entries=("$current_tmp"/*)
  shopt -u dotglob nullglob

  if [[ ${#entries[@]} -eq 1 && -d "${entries[0]}" && ! -L "${entries[0]}" ]]; then
    root="${entries[0]}"
    root_name="$(basename -- "$root")"
    target="$(unique_path "$dir" "$root_name")"
    mv -- "$root" "$target"
  else
    target="$(unique_path "$dir" "$base")"
    mkdir -p -- "$target"
    if [[ ${#entries[@]} -gt 0 ]]; then
      mv -- "${entries[@]}" "$target"/
    fi
  fi

  rm -rf -- "$current_tmp"
  current_tmp=""
done

exit "$status"
