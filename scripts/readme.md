# scripts

Helper shell scripts for day-to-day NixOS maintenance and initial machine setup. The folder is split into `QoL/` (commands used regularly after installation) and `setup/` (one-time bootstrap and scaffolding scripts).

## Layout

```text
scripts/
├── QoL/
│   ├── flake-update.sh
│   ├── home-switch.sh
│   ├── nix-search.sh
│   └── smart-rebuild.sh
└── setup/
    ├── bootstrap.sh
    ├── create-new-system.sh
    ├── create-ssh-github.sh
    └── template/
        ├── flake.nix.tpl
        ├── pc-config.nix.tpl
        ├── user-config.nix.tpl
        └── users.nix.tpl
```

## QoL scripts

`systems/general.nix` wraps `smart-rebuild.sh` and `home-switch.sh` into system-wide commands via `writeShellScriptBin`, making `nrebuild` and `hswitch` available directly in your shell.

### `QoL/smart-rebuild.sh` (`nrebuild`)

Rebuilds and switches the NixOS configuration for a host using `sudo nixos-rebuild switch --flake "$FLAKE_DIR#$TARGET_HOST"`, then sends a desktop notification on success or failure (when `notify-send` is available).

```sh
nrebuild                    # rebuild using $HOSTNAME
nrebuild some-host          # rebuild a specific host
CONFIG_ROOT=/path nrebuild  # explicitly override the config root
```

`CONFIG_ROOT` is resolved in this order:
1. The `CONFIG_ROOT` environment variable, if set.
2. The current git repository root (`git -C "$PWD" rev-parse --show-toplevel`), so running `nrebuild` inside a repo or worktree builds that checkout including uncommitted changes.
3. Fallback to `/nixos-config` when run outside a git repository.

Because Nix copies the flake from the working tree, newly created files must be staged in git before they are picked up.

### `QoL/home-switch.sh` (`hswitch`)

Applies the standalone Home Manager configuration for a host from `$CONFIG_ROOT/systems/<host>/flake` (`CONFIG_ROOT` defaults to the current git repo root, falling back to `/nixos-config`) using `home-manager switch --flake "$FLAKE_DIR" -b hm-backup`, with desktop notifications on completion.

```sh
hswitch              # switch using $HOSTNAME
hswitch some-host    # switch for a specific host
```

### `QoL/flake-update.sh`

Updates flake inputs inside `$CONFIG_ROOT/systems/<host>/flake` (`CONFIG_ROOT` defaults to the current git repo root, falling back to `/nixos-config`) using `nix flake update`, with desktop notifications on completion.

```sh
./scripts/QoL/flake-update.sh                      # update all inputs for $HOSTNAME
./scripts/QoL/flake-update.sh some-host            # update all inputs for some-host
./scripts/QoL/flake-update.sh "" input1 input2     # update specific inputs for $HOSTNAME
```

### `QoL/nix-search.sh`

Resolves an executable in `PATH` to its real path inside the Nix store via `readlink -f`, bypassing symlinks to show which package version is active. Its usage message refers to the command as `nsearch`.

```sh
./scripts/QoL/nix-search.sh <executable_name>
```

## Setup scripts

### `setup/bootstrap.sh`

First-run machine setup script (run with `sudo`). It clones the repository (or uses a local path passed as the second argument), syncs it into `/nixos-config`, copies `/etc/nixos/hardware-configuration.nix` into `systems/<hostname>/flake/hardware-configuration.nix` (or creates a placeholder), and stages it in git. The remaining steps continue with group setup and the first rebuild.

```sh
sudo ./scripts/setup/bootstrap.sh [hostname] [path/to/local/repo]
```

If no hostname is provided, it defaults to `general-pc`.

### `setup/create-new-system.sh`

Scaffolds a new machine directory under `$CONFIG_ROOT/systems/<pc-name>` (`CONFIG_ROOT` defaults to the current git repo root, falling back to `/nixos-config`) using the templates in `setup/template/`. It detects `boot.loader.grub.device` from `/etc/nixos/configuration.nix` and renders `flake.nix`, `default.nix`, `users/default.nix`, and `users/<username>/default.nix`.

```sh
./scripts/setup/create-new-system.sh <pc-name> <username> [nixpkgs-version]
```

`nixpkgs-version` defaults to `26.11`.

### `setup/create-ssh-github.sh`

Generates an `ed25519` SSH key at `~/.ssh/id_ed25519` if missing, adds it to `ssh-agent`, copies the public key to the clipboard (`wl-copy` or `xclip`), and tests authentication against `git@github.com`.

```sh
./scripts/setup/create-ssh-github.sh [your_email@example.com]
```

### `setup/template/`

Contains `.tpl` files rendered by `create-new-system.sh` with `{{PC_NAME}}`, `{{USER_NAME}}`, `{{GRUB_LINE}}`, and `{{NIXPKGS_VERSION}}` placeholders:

- `flake.nix.tpl`
- `pc-config.nix.tpl`
- `users.nix.tpl`
- `user-config.nix.tpl`

## Related

- [Root README](../readme.md)
- [functions/](../functions/readme.md)
- [src/](../src/readme.md)
