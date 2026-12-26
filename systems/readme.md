# systems/

This directory holds per-machine NixOS configurations and the shared base module imported by every host. Each machine lives in its own subdirectory named after its hostname and owns its own flake, lockfile, hardware configuration, and user definitions.

## Shared Base (`general.nix`)

`systems/general.nix` provides defaults shared across machines, using `lib.mkDefault` where host-specific overrides are expected:

- Imports core hardware modules from [../system-modules/readme.md](../system-modules/readme.md): `region.nix`, `sound.nix`, `networking.nix`, `printing.nix`, `systemd.nix`, and `keyboard-layout.nix`.
- Enables common services and desktop defaults: `gvfs`, `udisks2`, `xserver`, `sddm`, `xwayland`, `xdg.portal`, `plasma6` (overridden by hosts such as `accrrsd-pc-nix`), `hardware.graphics`, `polkit`, `firefox`, `git` (with LFS and `/nixos-config` as a safe directory), `dconf`, `xfconf`, `ntfs` support, and `systemd-boot` with EFI variables.
- Installs QoL wrapper commands into `environment.systemPackages` from `scripts/QoL/`: `nrebuild`, `hswitch`, `nupdate`, and `nsearch`, alongside common CLI tools (`tree`, `wget`, `home-manager`, `xdg-user-dirs`, `xdg-utils`, `killall`, `nix-index`, `deadnix`, `ouch`).
- Sets `nix.settings.experimental-features` to `["nix-command" "flakes"]`, allows unfree packages, creates the `nixos-editors` group, and exports `HOSTNAME` in `environment.sessionVariables`.
- Asserts that `networking.hostName` is overridden from `"default"`.

## How a System Flake Works

In `systems/accrrsd-pc-nix/flake/flake.nix`, the flake defines:

- Inputs: `nixpkgs` (`nixos-26.11`), `nixpkgs-old` (`nixos-25.11`), `nixpkgs-unstable`, `home-manager` (`release-26.11`), `nix-flatpak`, `nixcord`, `astal`, `ags`, and `zapret-discord-youtube`.
- Overlays: `oldpkgs` (from `nixpkgs-old`, pinned for `pywalfox-native`) and `unstable` (from `nixpkgs-unstable`).
- `nixosConfigurations.accrrsd-pc-nix`: builds the host using `./hardware-configuration.nix`, `../.` (`systems/accrrsd-pc-nix/default.nix`, which imports `../general.nix`, `./users`, and modules from `system-modules/`), Home Manager as a NixOS module, and `nix-flatpak`.
- `homeConfigurations.accrrsd`: standalone Home Manager entry point for `hswitch` previews (changes are not persisted across reboots).

## Rebuilding a System

Use the `nrebuild` command (from `scripts/QoL/smart-rebuild.sh`):

```sh
nrebuild                    # rebuild the host from $HOSTNAME
nrebuild some-host          # rebuild a specific host
CONFIG_ROOT=/path nrebuild  # build from an explicit config root
```

`smart-rebuild.sh` resolves `CONFIG_ROOT` from `$CONFIG_ROOT`, otherwise the current git repository top-level directory, falling back to `/nixos-config`. It then runs:

```sh
sudo nixos-rebuild switch --flake "$FLAKE_DIR#$TARGET_HOST"
```

## Creating a New System

Scaffold a new host directory using `scripts/setup/create-new-system.sh`:

```sh
./scripts/setup/create-new-system.sh <pc-name> <username> [nixpkgs-version]
```

The script reads `/etc/nixos/configuration.nix` to detect any `boot.loader.grub.device` setting (for BIOS systems), creates `systems/<pc-name>/flake/` and `systems/<pc-name>/users/<username>/`, and renders templates from `scripts/setup/template/` into `flake.nix`, `default.nix`, `users/default.nix`, and `users/<username>/default.nix`. `CONFIG_ROOT` defaults to the current git repository root (falling back to `/nixos-config`), and `nixpkgs-version` defaults to `26.11`.
