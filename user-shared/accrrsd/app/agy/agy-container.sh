#!/usr/bin/env bash
# Host-side wrapper: executes the Antigravity CLI inside the antigravity-cli
# Docker container. The one-off container shares the agy-proxy network
# namespace, so all CLI traffic goes through the MagicDNS DoH / AmneziaWG /
# 3proxy stack.
#
# Installed on PATH as `agy` and `dagy` by home-manager (see default.nix next
# to this file). AGY_CONTENT_DIR points at the docker-antigravity checkout
# (agy binary + images); override it if that checkout moves.
set -e

CONTENT_DIR="${AGY_CONTENT_DIR:-/mnt/hdd1/0_Armamentarium/1_docker_agy/content}"
COMPOSE_FILE="$CONTENT_DIR/docker-compose.yml"

PROXY_CONTAINER="agy-proxy"
CLI_IMAGE="antigravity-cli:latest"
WAIT_SECS=90

log() { echo "[agy-container] $*" >&2; }

# --- 1. Ensure the proxy container is running and healthy ----------------
running="$(docker inspect -f '{{.State.Running}}' "$PROXY_CONTAINER" 2>/dev/null || true)"
if [ "$running" != "true" ]; then
  log "proxy container '$PROXY_CONTAINER' is not running; starting it..."
  docker compose -f "$COMPOSE_FILE" up -d "$PROXY_CONTAINER" >&2
fi

health=""
for _ in $(seq 1 "$WAIT_SECS"); do
  health="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$PROXY_CONTAINER" 2>/dev/null || true)"
  if [ "$health" = "healthy" ] || [ "$health" = "none" ]; then
    break
  fi
  running="$(docker inspect -f '{{.State.Running}}' "$PROXY_CONTAINER" 2>/dev/null || true)"
  if [ "$running" != "true" ]; then
    log "error: '$PROXY_CONTAINER' exited while waiting for health (last status: ${health:-unknown})."
    exit 1
  fi
  sleep 1
done

running="$(docker inspect -f '{{.State.Running}}' "$PROXY_CONTAINER" 2>/dev/null || true)"
if [ "$running" != "true" ]; then
  log "error: '$PROXY_CONTAINER' is not running."
  exit 1
fi
health="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$PROXY_CONTAINER" 2>/dev/null || true)"
if [ "$health" != "healthy" ] && [ "$health" != "none" ]; then
  log "error: '$PROXY_CONTAINER' did not become healthy within ${WAIT_SECS}s (status: $health)."
  log "Check: docker compose -f $COMPOSE_FILE logs $PROXY_CONTAINER"
  exit 1
fi

# --- 2. Ensure the CLI image exists --------------------------------------
if ! docker image inspect "$CLI_IMAGE" >/dev/null 2>&1; then
  log "error: image '$CLI_IMAGE' not found. Build it with: cd $CONTENT_DIR && docker compose build antigravity-cli"
  exit 1
fi

# --- 3. Run agy in a one-off container -----------------------------------
WORK_DIR="$PWD"
if [ "$WORK_DIR" = "/" ]; then
  log "error: refusing to run from /; cd into a project directory first."
  exit 1
fi

TTY_FLAGS=(-i)
if [ -t 0 ]; then
  TTY_FLAGS+=(-t)
fi

# The current directory is mounted at the SAME path so every project/worktree
# stays a distinct project inside agy. Host environment variables are NOT
# forwarded: the container uses its own (baked-in PATH, container DNS/proxy).
exec docker run --rm "${TTY_FLAGS[@]}" \
  --network "container:$PROXY_CONTAINER" \
  -v "$CONTENT_DIR/agy-bin:/root/.local/bin" \
  -v "$CONTENT_DIR/agy-data:/root/.gemini" \
 -v "$CONTENT_DIR/agy-config:/root/.config" \
  -v "$CONTENT_DIR/patcher:/patcher" \
  -v "$WORK_DIR:$WORK_DIR" \
  -w "$WORK_DIR" \
  "$CLI_IMAGE" agy "$@"