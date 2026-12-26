# agy wrappers (`dagy` / `bagy`)

Installs two commands that run the same Antigravity CLI binary
(`content/agy-bin/agy` inside the docker-antigravity checkout) in different
environments:

| Command | Environment | Script |
| --- | --- | --- |
| `dagy` | one-off Docker container sharing `agy-proxy`'s network namespace (MagicDNS DoH + AmneziaWG + 3proxy) | `agy-container.sh` |
| `bagy` | `antigravity` distrobox (full system access; traffic routed through sing-box on `127.0.0.1:20171` via `HTTP(S)_PROXY`, bypass with `AGY_NO_PROXY=1`) | `agy-box.sh` |

There is intentionally **no bare `agy` command on PATH** — the agy binary is
only reached through `dagy`/`bagy` (each execs it by absolute path or inside
its container/distrobox), so removing `agy` does not affect them or the
distrobox. A future flake-based system-wide `agy` can be added later.

Both forward arguments and the current working directory, so they behave like a
native agy (e.g. `dagy --effort low --dangerously-skip-permissions`,
`bagy -p '...'`). `bagy` additionally supports the patcher subcommands
`patch1`/`patch2`/`patch3` (same patchers as the Docker entrypoint, run inside
the box against the same shared binary; `bagy patch2 status|patch|restore`
works without extra dependencies).

These copies are what home-manager installs (see `default.nix`); the
docker-antigravity repository keeps its own originals for standalone use. If
that checkout moves, update `contentDir` in `default.nix` (or export
`AGY_CONTENT_DIR` yourself).

`default.nix` builds the wrappers with `writeShellScriptBin` and installs them
via `home.packages` (`~/.nix-profile/bin`, already on `PATH`), and also adds
`~/.local/bin` to `PATH` for zsh (`programs.zsh.envExtra`).

Full documentation (flags, notes, troubleshooting): docker-antigravity README,
section "Two agy flavors: `dagy` (Docker) and `bagy` (Distrobox)".