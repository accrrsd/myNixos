#!/usr/bin/env bash
# usage example: ./create-new-system.sh <pc-name> <username> [nixpkgs-version] (optional)

set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <pc-name> <username> [nixpkgs-version]" >&2
  exit 1
fi

PC_NAME="$1"
USER_NAME="$2"
NIXPKGS_VERSION="${3:-26.11}"

CONFIG_ROOT="${CONFIG_ROOT:-$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || echo /nixos-config)}"
SYSTEMS_DIR="$CONFIG_ROOT/systems"
NEW_SYSTEM_DIR="$SYSTEMS_DIR/$PC_NAME"
FLAKE_DIR="$NEW_SYSTEM_DIR/flake"
USERS_DIR="$NEW_SYSTEM_DIR/users/$USER_NAME"
TEMPLATE_DIR="$CONFIG_ROOT/scripts/setup/template"

if [[ -e "$NEW_SYSTEM_DIR" ]]; then
  echo "[!] Error: target system directory already exists: $NEW_SYSTEM_DIR" >&2
  exit 1
fi

if [[ ! -f /etc/nixos/configuration.nix ]]; then
  echo "[!] Error: /etc/nixos/configuration.nix not found" >&2
  exit 1
fi

GRUB_LINE=$(grep -E 'boot\.loader\.grub\.device' /etc/nixos/configuration.nix || true)
if [[ -z "$GRUB_LINE" ]]; then
  echo "[→] Warning: boot.loader.grub.device not found in /etc/nixos/configuration.nix, probably using UEFI"
fi

echo "=== Creating $USER_NAME@$PC_NAME (nixpkgs $NIXPKGS_VERSION) ==="

mkdir -p "$FLAKE_DIR" "$USERS_DIR/app" "$USERS_DIR/dotfiles"

# Safe literal replacement (avoids sed delimiter/escaping issues).
render_template() {
  local src="$1"
  local dst="$2"
  local content
  content="$(<"$src")"
  content="${content//\{\{PC_NAME\}\}/$PC_NAME}"
  content="${content//\{\{USER_NAME\}\}/$USER_NAME}"
  content="${content//\{\{GRUB_LINE\}\}/$GRUB_LINE}"
  content="${content//\{\{NIXPKGS_VERSION\}\}/$NIXPKGS_VERSION}"
  printf '%s\n' "$content" > "$dst"
}

render_template "$TEMPLATE_DIR/flake.nix.tpl" "$FLAKE_DIR/flake.nix"
render_template "$TEMPLATE_DIR/pc-config.nix.tpl" "$NEW_SYSTEM_DIR/default.nix"
render_template "$TEMPLATE_DIR/users.nix.tpl" "$NEW_SYSTEM_DIR/users/default.nix"
render_template "$TEMPLATE_DIR/user-config.nix.tpl" "$USERS_DIR/default.nix"

echo "[✓] Done. New config was created in $NEW_SYSTEM_DIR"
