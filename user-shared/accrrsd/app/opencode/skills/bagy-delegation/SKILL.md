---
name: Bagy Delegation
description: >-
  Delegate repository code changes to external bagy/dagy agents (Antigravity CLI
  in distrobox/docker, coordinated via herdr) instead of internal subagent
  tools. Use whenever a task requires editing repository files and should be
  delegated to an agent.
---

# Delegation via bagy/dagy

## Rule

Any task that requires modifying repository files MUST be delegated to **bagy**
(Antigravity CLI in distrobox). Do NOT use OpenCode's internal `subagent` tools
for repository tasks — the user wants real agent sessions (bagy/dagy) doing the
work, not internal subagents.

The lead agent (coordinator) only: writes spec files, verifies results (diffs,
builds), runs `git add` (never commit), and answers the user.

## bagy vs dagy

- **bagy** (default): Antigravity CLI in distrobox. **HAS full system access**
  (git, wl-copy, host files, etc.), shares host `~/.gemini`. Symlink
  `~/.local/bin/bagy`. Distrobox is a container with an FHS rootfs, but host
  network, host PID namespace, and a visible host root — so system utilities are
  available.
- **dagy** (fallback): **NO system access** — runs in a plain docker container
  (`agy-container.sh`) with an isolated filesystem: NO git and most host
  utilities inside. Use only if bagy is broken (eligibility patch lost after a
  CLI update, container issue). For tasks where the agent needs git/system
  utilities, dagy is NOT suitable.
- Current HM-managed PATH state (`user-shared/accrrsd/app/agy/default.nix`): `dagy` runs `agy-container.sh` (Docker), `bagy` runs `agy-box.sh` (distrobox). There is **no bare `agy` command** — the agy binary is only reached through dagy/bagy (each execs it by absolute path or inside its container/distrobox). `~/.local/bin` is on `PATH` for manual overrides.
- If the agent reports "Eligibility Check failed" — the patch is gone; ask the
  user to re-issue the patch (`bagy patch2 status|patch`) or switch to dagy.
  Do NOT fix the patch yourself.

## Method 1: bagy print-mode (one-shot tasks) — preferred

1. Write a self-contained spec to `/tmp/opencode/spec-<task>.md`:
   stack context, files, task description, HARD edit zone, constraints,
   report format (files file:lines, open questions).
2. Run from the repository root:

   ```bash
   bagy --effort low --dangerously-skip-permissions \
     --print-timeout 300s --output-format json \
     -p "$(cat /tmp/opencode/spec-<task>.md)"
   ```

   For large tasks increase the timeout (`--print-timeout 900s`).
3. The response is JSON: `.status`, `.response`, `.duration_seconds`.
4. Verify the result (see below); on success `git add` the affected files.

## Method 2: herdr pane API (interactive/long sessions)

herdr agent detection does NOT work for containerized agy (the process is
re-parented inside the container, separate process group) — do NOT use
`agent prompt`/`agent wait`. The working path is the pane-level API:

```bash
# 1. new pane in the repo cwd
herdr pane split w1:p1 --direction down --cwd <repo>
# 2. start the TUI (detection will not bind — that's fine, ignore the timeout)
herdr agent start <name> --kind agy --pane <pane_id> --timeout 120000
# 3. task as one paragraph + Enter
herdr pane send-text <pane_id> '<task>'
herdr pane send-keys <pane_id> Enter
# 4. poll until idle: while working the output contains "esc to cancel";
#    idle means the prompt returned
herdr pane read <pane_id>
# 5. read the agent report from pane read; close the pane afterwards
herdr pane close <pane_id>
```

Caveats:
- `herdr pane wait-output --match <marker>` also matches the echoed prompt —
  the completion marker must not appear in the task text, or use a poll loop.
- `HERDR_*` env vars are forwarded into distrobox; the antigravity-cli hook
  integration is installed (`~/.gemini/config/hooks/`), but the session report
  does not replace detection.

## ALWAYS include in a spec (NixOs-Config/AGS project constraints)

- AGS transparency is strictly single-level: `alpha(@window_bg_color, op)` in
  background; NEVER CSS `opacity` on surfaces.
- Inline CSS only as full selectors (`.class { ... }`) via
  `createComputed` — gnim wraps brace-less CSS in `* {}` and cascades it onto
  descendants.
- Do NOT run ags/nix builds or tests — verification is done by the lead
  (`ags bundle`).
- Do NOT run `git add`/`git commit` — the lead does that.
- Static syntax checking of TS/TSX/SCSS/JSON is mandatory.
- Report: changed files (file:lines), the essence of each change, what was
  statically checked, open questions/risks.

## Lead verification

1. `git diff` over the task zone — edits are targeted, the zone is not violated.
2. For AGS: `ags bundle user-shared/accrrsd/app/ags/src/app.ts /tmp/opencode/ags-out -r user-shared/accrrsd/app/ags/src -g 4` — exit 0.
3. `git add` the affected files (NEVER commit).
4. For runtime behavior — flag it in the report to the user (live-system check).

## When an internal subagent IS acceptable

Only for read-only tasks (code search, research), never for writing to the
repository.