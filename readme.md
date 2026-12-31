# NixOS Config

Personal NixOS and home-manager configuration managed with flakes, targeting a Hyprland desktop for user `accrrsd`. It serves as the entry point to the repository layout, initial machine setup, and day-to-day rebuild commands.

## Repository layout

| Directory | Purpose |
| --- | --- |
| [`systems/`](systems/readme.md) | Per-machine NixOS configurations, each with its own `flake/` directory (`flake.nix` and `flake.lock`). |
| [`system-modules/`](system-modules/readme.md) | Reusable system-level Nix modules (`hardware/`, `app/`, and `0_legacy/`). |
| [`user-modules/`](user-modules/readme.md) | Reusable user-level Nix modules. |
| [`user-shared/`](user-shared/readme.md) | Shared user configuration for `accrrsd` (`settings.nix` and `app/`, including AGS and Hyprland). |
| [`scripts/`](scripts/readme.md) | Quality-of-life scripts (`smart-rebuild.sh`, `home-switch.sh`) and setup scripts. |
| [`flake-modules/`](flake-modules/readme.md) | Standalone flakes decoupled from the system configuration (currently `ai/` with PyTorch and `llama.cpp`, and `strata/` with the Strata inference engine). |
| [`functions/`](functions/readme.md) | Shared Nix helper functions. |
| [`src/`](src/readme.md) | Static assets such as wallpapers, sounds, and `application.menu`. |

## Quick start

### Fresh machine

Run `scripts/setup/bootstrap.sh` with `sudo` to prepare a new host. It clones the repository (or uses a local path), creates `/nixos-config`, copies `/etc/nixos/hardware-configuration.nix`, sets up the `nixos-editors` group with write permissions on `/nixos-config`, and runs the initial `nixos-rebuild switch` and `home-manager switch`.

```bash
sudo ./scripts/setup/bootstrap.sh [hostname] [path/to/local/repo]
```

If no hostname is provided, it defaults to `general-pc`. When booting from `general-pc` as a starting point, verify `boot.loader.grub.device` in its `hardware-configuration.nix` (adjust it for BIOS or comment it out for UEFI; you can inspect `/etc/nixos/configuration.nix` from a clean install).

All future edits live in `/nixos-config` rather than `/etc/nixos`.

### Day-to-day rebuilds

In `zsh`, two commands wrap the QoL scripts:

- `nrebuild` (`scripts/QoL/smart-rebuild.sh`) rebuilds the NixOS system configuration:

  ```bash
  nrebuild                    # uses $HOSTNAME
  nrebuild some-host          # targets a specific host
  CONFIG_ROOT=/path nrebuild  # overrides the config root
  ```

  `CONFIG_ROOT` defaults to the current git worktree (`git rev-parse --show-toplevel`), falling back to `/nixos-config` when run outside a git repository. Uncommitted changes are included, though untracked files may be ignored by Nix unless staged.

- `hswitch` (`scripts/QoL/home-switch.sh`) applies home-manager changes from `/nixos-config`:

  ```bash
  hswitch                     # uses $HOSTNAME
  hswitch some-host           # targets a specific host
  ```

## Creating a new system

To scaffold a new machine configuration under `systems/<pc-name>/`, run:

```bash
/nixos-config/scripts/setup/create-new-system.sh <pc-name> <username> [nixpkgs-version]
```

The script reads `boot.loader.grub.device` from `/etc/nixos/configuration.nix`, defaults `nixpkgs-version` to `26.11`, and renders templates from `scripts/setup/template/` into `systems/<pc-name>/` (`flake/flake.nix`, `default.nix`, `users/default.nix`, `users/<username>/default.nix`).

See [`systems/readme.md`](systems/readme.md) for details on how per-machine configurations are organized.
