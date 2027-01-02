#!/usr/bin/env python3
"""
Standalone launcher backend for AGS, rofi, and custom TUI launchers.

Modes:
  search <query>     Output matching items as a JSON array.
  exec [json]        Execute an item JSON object (from arg or stdin).
  rofi [selection]   Rofi script mode (use with: rofi -show l -modes "l:launcher-core.py rofi").

Zero external dependencies (Python 3 stdlib only).
Reads commands from ~/.config/ags-settings.json (app_launcher.commands).
"""

from __future__ import annotations

import configparser
import datetime
import json
import os
import re
import shlex
import subprocess
import sys
import urllib.parse
from pathlib import Path
from typing import Any

HOME = Path.home()
SETTINGS_PATH = HOME / ".config" / "ags-settings.json"
APPIMAGES_DIR = HOME / "AppImages"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local" / "state")) / "ags-launcher"
TERMINAL = "foot"

FIELD_CODE_RE = re.compile(r"%[uUfFkicd]")


def load_commands() -> dict[str, dict[str, Any]]:
    try:
        data = json.loads(SETTINGS_PATH.read_text(encoding="utf-8"))
        cmds = data.get("app_launcher", {}).get("commands", {})
        if isinstance(cmds, dict):
            return cmds
    except Exception:
        pass
    return {}


def desktop_dirs() -> list[Path]:
    dirs: list[Path] = []
    xdg_data_home = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local" / "share"))
    dirs.append(xdg_data_home / "applications")
    xdg_data_dirs = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share")
    for raw in xdg_data_dirs.split(":"):
        if raw:
            dirs.append(Path(raw) / "applications")
    return dirs


def search_desktop_apps(query: str) -> list[dict[str, Any]]:
    q = query.lower()
    seen: set[str] = set()
    items: list[dict[str, Any]] = []

    for base in desktop_dirs():
        if not base.is_dir():
            continue
        for entry in base.glob("*.desktop"):
            try:
                parser = configparser.ConfigParser(interpolation=None)
                parser.read(entry, encoding="utf-8")
                if not parser.has_section("Desktop Entry"):
                    continue
                sec = parser["Desktop Entry"]
                if sec.get("Type", "Application") != "Application":
                    continue
                if sec.get("NoDisplay", "").lower() == "true":
                    continue
                if sec.get("Hidden", "").lower() == "true":
                    continue

                name = sec.get("Name", "").strip()
                exec_cmd = sec.get("Exec", "").strip()
                icon = sec.get("Icon", "application-x-executable").strip()
                if not name or not exec_cmd:
                    continue

                key = entry.name or name
                if key in seen:
                    continue

                generic = sec.get("GenericName", "")
                keywords = sec.get("Keywords", "")
                haystack = f"{name} {generic} {keywords} {entry.stem}".lower()
                if q not in haystack:
                    continue

                seen.add(key)
                items.append(
                    {
                        "id": key,
                        "name": name,
                        "icon": icon,
                        "kind": "desktop",
                        "payload": {"exec": exec_cmd, "name": name},
                    }
                )
            except Exception:
                continue

    return items


def search_appimages(query: str) -> list[dict[str, Any]]:
    q = query.lower()
    items: list[dict[str, Any]] = []
    if not APPIMAGES_DIR.is_dir():
        return items

    try:
        for entry in sorted(APPIMAGES_DIR.iterdir()):
            if not entry.is_file():
                continue
            name = entry.name
            is_appimage = name.endswith(".AppImage")
            is_executable = os.access(entry, os.X_OK)
            if not is_appimage and not is_executable:
                continue

            base_name = name[: -len(".AppImage")] if is_appimage else name
            display_name = base_name.replace("_", " ")
            if q not in display_name.lower() and q not in name.lower():
                continue

            items.append(
                {
                    "id": f"appimage-{name}" if is_appimage else f"exec-{name}",
                    "name": display_name,
                    "icon": "application-x-executable",
                    "kind": "appimage" if is_appimage else "exec",
                    "payload": {"path": str(entry), "baseName": base_name},
                }
            )
    except Exception:
        pass

    return items


def eval_calc(expr: str, cmd_name: str = "Calculator", icon: str = "accessories-calculator") -> list[dict[str, Any]]:
    expr = expr.strip()
    if not expr:
        return [
            {
                "id": f"calc-{cmd_name}-empty",
                "name": "Type expression...",
                "icon": icon,
                "kind": "calc",
                "payload": {"expr": "", "result": ""},
            }
        ]

    try:
        proc = subprocess.run(
            ["qalc", "-terse", expr],
            capture_output=True,
            text=True,
            timeout=5,
        )
        res = proc.stdout.strip()
    except Exception:
        res = ""

    if res:
        display = f"{expr} = {res}"
        return [
            {
                "id": f"calc-{cmd_name}-{display}",
                "name": display,
                "icon": icon,
                "kind": "calc",
                "payload": {"expr": expr, "result": res},
            }
        ]

    return [
        {
            "id": f"calc-{cmd_name}-{expr}-err",
            "name": expr,
            "icon": icon,
            "kind": "calc",
            "payload": {"expr": expr, "result": ""},
        }
    ]


def format_time_item(cmd_name: str = "time", icon: str = "preferences-system-time") -> dict[str, Any]:
    now = datetime.datetime.now()
    time_str = now.strftime("%H:%M")
    weekday = now.strftime("%A")
    date_str = now.strftime("%d.%m.%y")
    first_day = now.replace(day=1)
    week_of_month = (now.day + first_day.weekday() - 1) // 7 + 1
    next_month = (now.replace(day=28) + datetime.timedelta(days=4)).replace(day=1)
    days_in_month = (next_month - datetime.timedelta(days=1)).day
    formatted = f"{time_str} - {weekday}, {date_str}, неделя {week_of_month}, {now.day}/{days_in_month}"
    return {
        "id": f"time-{cmd_name}-{formatted}",
        "name": formatted,
        "icon": icon,
        "kind": "time",
        "payload": {"formatted": formatted},
    }


def search_command(command_string: str) -> list[dict[str, Any]]:
    commands = load_commands()
    parts = command_string.strip().split(None, 1)
    command_key = parts[0] if parts else ""
    args = parts[1] if len(parts) > 1 else ""

    if not command_key:
        return [
            {
                "id": f"cmd-{key}",
                "name": f"{cmd.get('name') or key} (>{key})",
                "icon": cmd.get("icon") or "system-run",
                "kind": "command_prefix",
                "payload": {"key": key},
            }
            for key, cmd in commands.items()
        ]

    cmd = commands.get(command_key)
    if cmd:
        cmd_type = cmd.get("type")
        cmd_name = cmd.get("name") or command_key
        icon = cmd.get("icon") or "system-run"

        if cmd_type == "calc":
            return eval_calc(args, cmd_name, cmd.get("icon") or "accessories-calculator")

        if cmd_type == "time":
            return [format_time_item(cmd_name, cmd.get("icon") or "preferences-system-time")]

        if cmd_type == "launch":
            exec_str = cmd.get("exec") or ""
            command_to_run = exec_str
            url_args = urllib.parse.quote(args, safe="")
            if "{urlargs}" in exec_str:
                command_to_run = exec_str.replace("{urlargs}", url_args)
            elif "{args}" in exec_str:
                command_to_run = exec_str.replace("{args}", args)
            elif args:
                command_to_run = f"{exec_str} {args}"
            return [
                {
                    "id": f"launch-{cmd_name}-{args or 'empty'}",
                    "name": f"{cmd_name}{f' ({args})' if args else ''}",
                    "icon": icon,
                    "kind": "launch",
                    "payload": {"command": command_to_run},
                }
            ]
        return []

    matching = [(k, c) for k, c in commands.items() if k.startswith(command_key)]
    return [
        {
            "id": f"cmd-{key}",
            "name": f"{c.get('name') or key} (>{key})",
            "icon": c.get("icon") or "system-run",
            "kind": "command_prefix",
            "payload": {"key": key},
        }
        for key, c in matching
    ]


def search(query: str) -> list[dict[str, Any]]:
    if not query:
        return []
    if query.startswith("="):
        return eval_calc(query[1:])
    if query.startswith(">"):
        return search_command(query[1:])
    return search_desktop_apps(query) + search_appimages(query)


def execute_item(item: dict[str, Any]) -> None:
    kind = item.get("kind")
    payload = item.get("payload") or {}

    if kind == "desktop":
        raw_exec = payload.get("exec", "")
        clean_exec = FIELD_CODE_RE.sub("", raw_exec).strip()
        if clean_exec:
            subprocess.Popen(
                ["setsid", "-f", "sh", "-c", f"exec {clean_exec} >/dev/null 2>&1"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    elif kind == "appimage":
        path = payload.get("path", "")
        base_name = payload.get("baseName", "appimage")
        if path:
            log_file = STATE_DIR / f"{base_name}.log"
            sh = (
                f"mkdir -p {shlex.quote(str(STATE_DIR))} && "
                f"exec appimage-run {shlex.quote(path)} >> {shlex.quote(str(log_file))} 2>&1"
            )
            subprocess.Popen(
                ["setsid", "-f", "sh", "-c", sh],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    elif kind == "exec":
        path = payload.get("path", "")
        if path:
            subprocess.Popen(
                ["setsid", "-f", TERMINAL, "-e", path],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    elif kind == "calc":
        result = payload.get("result", "")
        if result:
            subprocess.Popen(
                ["wl-copy", result],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
    elif kind == "launch":
        cmd = payload.get("command", "")
        if cmd:
            subprocess.Popen(
                ["setsid", "-f", "sh", "-c", f"exec {cmd} >/dev/null 2>&1"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    elif kind == "time":
        subprocess.Popen(
            ["ags", "request", "time"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def rofi_mode(selection: str | None) -> None:
    if selection:
        info = os.environ.get("ROFI_INFO")
        if info:
            execute_item(json.loads(info))
            return

    query = os.environ.get("ROFI_INPUT", "")
    # When opened with no query, list all desktop apps and commands.
    items = search(query) if query else search_desktop_apps("") + search_appimages("") + search_command("")
    for item in items:
        info = json.dumps(item, ensure_ascii=False)
        print(f"{item['name']}\0icon\x1f{item['icon']}\x1finfo\x1f{info}")


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("Usage: launcher-core.py <search|exec|rofi> [arg]", file=sys.stderr)
        return 1

    mode = argv[1]
    if mode == "search":
        query = argv[2] if len(argv) > 2 else ""
        print(json.dumps(search(query), ensure_ascii=False))
        return 0

    if mode == "exec":
        raw = argv[2] if len(argv) > 2 else sys.stdin.read()
        if not raw.strip():
            return 1
        execute_item(json.loads(raw))
        return 0

    if mode == "rofi":
        selection = argv[2] if len(argv) > 2 else None
        rofi_mode(selection)
        return 0

    print(f"Unknown mode: {mode}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
