#!/usr/bin/env bash
# Host-side wrapper: executes the Antigravity CLI inside the 'antigravity'
# distrobox — Ubuntu rootfs (FHS on NixOS), host network, full system access
# (privileged container, host PID namespace, host root visible at /run/host).
# Counterpart of agy-container.sh (`agy`/`dagy`): same CLI binary, different
# environment.
#
# Installed on PATH as `bagy` by home-manager (see default.nix next to this
# file). AGY_CONTENT_DIR points at the docker-antigravity checkout (agy
# binary); override it if that checkout moves.
#
# Also supports the patcher subcommands from the Docker entrypoint:
#   bagy patch1|patch2|patch3 [args...]
# They patch the SAME shared binary (content/agy-bin/agy) as the Docker
# flavor does. `bagy patch2` additionally accepts the scriptable manager.py
# verbs (status|patch|restore|accounts) — stdlib-only, no extra deps; the
# interactive menu needs rich/questionary/prompt-toolkit inside the box.
#
# By default agy traffic is routed through sing-box (system service, HTTP
# inbound on 127.0.0.1:20171), which resolves Google/Antigravity domains via
# MagicDNS DoH — that is what the server-side eligibility check requires.
# Disable with AGY_NO_PROXY=1; override the endpoint with AGY_PROXY_URL
# (e.g. the docker stack's 3proxy: http://127.0.0.1:8080).
set -e

CONTENT_DIR="${AGY_CONTENT_DIR:-/mnt/hdd1/0_Armamentarium/1_docker_agy/content}"
AGY_BIN="$CONTENT_DIR/agy-bin/agy"
PATCHER_DIR="$CONTENT_DIR/patcher"

BOX_NAME="${AGY_BOX_NAME:-antigravity}"

log() { echo "[agy-box] $*" >&2; }

# --- 0. Route through sing-box (unless disabled) --------------------------
# The server-side eligibility check requires Google/Antigravity domains to
# resolve through MagicDNS. sing-box (system service) exposes an HTTP inbound
# on 127.0.0.1:20171 that does exactly that (Google domains -> MagicDNS DoH,
# everything else -> direct). agy honours the standard proxy env vars and
# distrobox forwards them into the box. Set AGY_NO_PROXY=1 to bypass, or
# override the endpoint via AGY_PROXY_URL / AGY_PROXY_PORT (e.g. the docker
# stack's 3proxy: AGY_PROXY_URL=http://127.0.0.1:8080).
if [ "${AGY_NO_PROXY:-0}" != "1" ]; then
  AGY_PROXY_URL="${AGY_PROXY_URL:-http://127.0.0.1:${AGY_PROXY_PORT:-20171}}"
  export HTTP_PROXY="$AGY_PROXY_URL"
  export HTTPS_PROXY="$AGY_PROXY_URL"
fi

# --- 1. Ensure the distrobox exists and is running -----------------------
running="$(docker inspect -f '{{.State.Running}}' "$BOX_NAME" 2>/dev/null || true)"
if [ "$running" != "true" ]; then
  log "distrobox '$BOX_NAME' is not running; starting it..."
  if ! docker start "$BOX_NAME" >&2; then
    log "error: cannot start '$BOX_NAME' (does the distrobox exist? create it with:)"
    log "  distrobox create --name $BOX_NAME --image ubuntu:24.04"
    exit 1
  fi
fi

# --- 1.5. Ensure python3 lives in the box ----------------------------------
# A fresh `ubuntu` box ships without python, and agy runs python commands
# often — install the basics once if they are missing (idempotent: skipped
# when python3 is already there). Non-fatal: if apt fails (no network), the
# agent still runs and only python-dependent work is affected.
if ! distrobox-enter "$BOX_NAME" -- python3 --version >/dev/null 2>&1; then
  log "python3 missing in the box; installing python3/pip/venv (one-time)..."
  if ! distrobox-enter "$BOX_NAME" -- sudo bash -c \
    'apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y python3 python3-pip python3-venv'; then
    log "warning: python bootstrap failed; continuing without it."
  fi
fi

# --- 2. Patcher subcommands (mirror content/agy-entrypoint.sh) -----------
case "${1:-}" in
  patch1)
    # Open AG Patcher (interactive menu)
    shift
    PATCHER_BIN="$PATCHER_DIR/Open_AG_Patcher_Linux_x64"
    if [ ! -f "$PATCHER_BIN" ]; then
      log "error: $PATCHER_BIN not found."
      exit 1
    fi
    chmod +x "$PATCHER_BIN" 2>/dev/null || true
    exec distrobox-enter "$BOX_NAME" -- "$PATCHER_BIN" "$@"
    ;;
  patch2)
    # Eligibility Patcher: turns the eligibility/location screen off in the
    # CLI binary. No args -> interactive menu; with args -> scriptable verbs
    # (status|patch|restore|accounts), stdlib-only.
    shift
    MANAGER_PY="$PATCHER_DIR/eligbility-patcher/manager.py"
    if [ ! -f "$MANAGER_PY" ]; then
      log "error: $MANAGER_PY not found."
      exit 1
    fi
    if [ $# -eq 0 ]; then
      if ! distrobox-enter "$BOX_NAME" -- python3 -c 'import rich, questionary, prompt_toolkit' >/dev/null 2>&1; then
        log "error: the interactive menu needs extra python packages in the box. Install once:"
        log "  distrobox-enter $BOX_NAME -- bash -c 'apt-get update && apt-get install -y python3-pip && python3 -m pip install --break-system-packages rich \"questionary>=2\" \"prompt-toolkit>=3.0.34,<4\"'"
        log "or use scriptable mode (no extra deps): bagy patch2 status|patch|restore|accounts"
        exit 1
      fi
      set -- menu
    fi
    exec distrobox-enter "$BOX_NAME" -- python3 "$MANAGER_PY" "$@" --path-cli "$AGY_BIN"
    ;;
  patch3)
    # Antigravity Cleaner, Fixer & Patcher Pro (interactive TUI)
    shift
    CLEANER_BIN="$PATCHER_DIR/antigravity-cleaner-linux-amd64"
    if [ ! -f "$CLEANER_BIN" ]; then
      log "error: $CLEANER_BIN not found."
      log "Download antigravity-cleaner-linux-amd64 from"
      log "https://github.com/dalroot/antigravity-cleaner/releases and place it into content/patcher/."
      exit 1
    fi
    chmod +x "$CLEANER_BIN" 2>/dev/null || true
    exec distrobox-enter "$BOX_NAME" -- "$CLEANER_BIN" "$@"
    ;;
esac

# --- 3. Ensure the agy binary exists --------------------------------------
if [ ! -x "$AGY_BIN" ]; then
  log "error: '$AGY_BIN' not found or not executable."
  exit 1
fi

# --- 4. Enter the box and exec agy with all arguments ---------------------
# distrobox-enter keeps the current working directory (host paths like /mnt
# and /home are visible inside the box) and forwards the TTY for interactive
# use. Commands run as your user with HOME=$HOME, so the CLI state lives in
# ~/.gemini (shared with the host's native agy) — NOT with the Docker
# flavor's content/agy-data.
exec distrobox-enter "$BOX_NAME" -- "$AGY_BIN" "$@"
