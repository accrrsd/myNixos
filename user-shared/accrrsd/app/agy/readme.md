# agy wrappers (`dagy` / `bagy`)

Installs two commands that run the same Antigravity CLI binary
(`content/agy-bin/agy` inside the docker-antigravity checkout) in different
environments:

| Command | Environment | Script |
| --- | --- | --- |
| `agy` | native NixOS (nixpkgs binary, eligibility-patched at build time; routed through sing-box on `127.0.0.1:20171` like `bagy`, bypass with `AGY_NO_PROXY=1`) | inline in `default.nix` |
| `dagy` | one-off Docker container sharing `agy-proxy`'s network namespace (MagicDNS DoH + AmneziaWG + 3proxy) | `agy-container.sh` |
| `bagy` | `antigravity` distrobox (full system access; traffic routed through sing-box on `127.0.0.1:20171` via `HTTP(S)_PROXY`, bypass with `AGY_NO_PROXY=1`) | `agy-box.sh` |

A bare **`agy` is on PATH** too: nixpkgs' `antigravity-cli`, rebuilt with the
eligibility patch (location gate off) baked in at build time (see
`default.nix`). The patcher writes in place, which can never work against the
read-only Nix store, so the package's `postInstall` patches a scratch copy of
the binary and installs that instead. The `dagy`/`bagy` wrappers still use
their own checkout binary and are unaffected. If a nixpkgs bump ever fails the
build with "gate signature not found", the patcher needs an update for the new
CLI version.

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

## Python for the agent

`agy` runs python commands often, so every flavor has a basic toolchain:

| Flavor | Python |
| --- | --- |
| `agy` (native) | `python3` with `pip`, `requests`, `numpy`, `rich` from `user-modules/utils/code-libs.nix`, plus `uv` and `ruff` on `PATH` |
| `bagy` (distrobox) | the box bootstraps `python3`/`python3-pip`/`python3-venv` via apt if missing (`agy-box.sh`) |
| `dagy` (Docker) | the `antigravity-cli` image already installs `python3`/`python3-pip`/`python3-venv` (+ the patcher TUI deps) in its Dockerfile |

`user-modules/utils/code-libs.nix` owns the profile's single `python3`; this
module deliberately ships no python of its own. Home-manager links
`home.packages` with `buildEnv`, which rejects two packages shipping
`bin/python3` — a second python would fail the whole build. Add libraries to
the `python` binding in `code-libs.nix`, never a second python package.

Note for scripts: the Nix store is read-only, so a bare `pip install` into the
system interpreter fails by design — use `uv pip install` inside a `uv venv`,
or `python3 -m venv .venv && .venv/bin/pip install ...`.

Full documentation (flags, notes, troubleshooting): docker-antigravity README,
section "Two agy flavors: `dagy` (Docker) and `bagy` (Distrobox)".