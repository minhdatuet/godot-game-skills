#!/usr/bin/env python3
"""Shared helpers for launching Godot from the QA scripts.

Locates the editor binary, wraps it in a virtual display when none exists, runs
it with a hard timeout, and classifies engine output into script errors, engine
errors, and warnings. Imported by run_godot_evidence.py, run_bot_playtest.py and
check_project.py; running it directly prints the resolved command.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path

BINARY_ENV_VARS = ("GODOT", "GODOT_BIN")
BINARY_NAMES = ("godot", "godot4", "godot-4", "Godot")

SCRIPT_ERROR = re.compile(r"^(SCRIPT ERROR|USER SCRIPT ERROR|Parse Error|.*Parse Error:)", re.IGNORECASE)
ENGINE_ERROR = re.compile(r"^(ERROR|USER ERROR):", re.IGNORECASE)
WARNING = re.compile(r"^(WARNING|USER WARNING):", re.IGNORECASE)


class GodotNotFound(RuntimeError):
    pass


def find_godot(explicit: str | None = None) -> list[str]:
    """Return the command prefix that launches Godot (a list, so Flatpak works)."""
    candidates: list[str] = []
    if explicit:
        candidates.append(explicit)
    for name in BINARY_ENV_VARS:
        value = os.environ.get(name)
        if value:
            candidates.append(value)
    for candidate in candidates:
        path = shutil.which(candidate) or (candidate if Path(candidate).is_file() else None)
        if path:
            return [path]
        raise GodotNotFound(f"Godot binary not found at {candidate!r} (from --godot / GODOT / GODOT_BIN)")
    for name in BINARY_NAMES:
        path = shutil.which(name)
        if path:
            return [path]
    for pattern_dir in (Path.home() / ".local/bin", Path("/usr/local/bin"), Path("/opt/godot")):
        if pattern_dir.is_dir():
            for entry in sorted(pattern_dir.glob("Godot*")):
                if entry.is_file() and os.access(entry, os.X_OK):
                    return [str(entry)]
    flatpak = shutil.which("flatpak")
    if flatpak:
        listed = subprocess.run([flatpak, "list", "--app", "--columns=application"], capture_output=True, text=True)
        if "org.godotengine.Godot" in listed.stdout:
            return [flatpak, "run", "org.godotengine.Godot"]
    raise GodotNotFound(
        "No Godot binary found. Set GODOT=/path/to/godot, pass --godot, or put `godot` on PATH. "
        "Do not claim scenes were opened or scripts parsed without one."
    )


def display_prefix(need_display: bool = True) -> list[str]:
    """Prefix for commands that must render pixels (not for --headless runs)."""
    if not need_display or sys.platform != "linux":
        return []
    if os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY"):
        return []
    xvfb = shutil.which("xvfb-run")
    if xvfb:
        return [xvfb, "-a", "-s", "-screen 0 1920x1080x24"]
    raise GodotNotFound(
        "No display for a rendering capture: run from a desktop session or install xvfb "
        "(`xvfb-run`). Godot's --headless mode uses a dummy renderer and cannot produce pixels."
    )


@dataclass
class RunResult:
    returncode: int
    output: str
    seconds: float
    timed_out: bool = False
    script_errors: list[str] = field(default_factory=list)
    engine_errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)


def classify(output: str, ignore: list[re.Pattern[str]] | None = None) -> tuple[list[str], list[str], list[str]]:
    script_errors: list[str] = []
    engine_errors: list[str] = []
    warnings: list[str] = []
    for raw in output.splitlines():
        line = raw.strip()
        if not line or any(pattern.search(line) for pattern in (ignore or [])):
            continue
        if SCRIPT_ERROR.match(line):
            script_errors.append(line)
        elif ENGINE_ERROR.match(line):
            engine_errors.append(line)
        elif WARNING.match(line):
            warnings.append(line)
    return script_errors, engine_errors, warnings


def run(
    command: list[str],
    *,
    cwd: Path | None = None,
    timeout: float = 120.0,
    ignore: list[re.Pattern[str]] | None = None,
) -> RunResult:
    started = time.monotonic()
    timed_out = False
    try:
        process = subprocess.run(
            command,
            cwd=cwd,
            text=True,
            capture_output=True,
            timeout=timeout,
            env={**os.environ, "GODOT_DISABLE_LEAK_CHECKS": "1"},
        )
        output = (process.stdout or "") + "\n" + (process.stderr or "")
        code = process.returncode
    except subprocess.TimeoutExpired as exc:
        timed_out = True
        def decode(value: object) -> str:
            return value.decode("utf-8", "replace") if isinstance(value, bytes) else (value or "")  # type: ignore[return-value]
        output = decode(exc.stdout) + "\n" + decode(exc.stderr)
        code = -9
    script_errors, engine_errors, warnings = classify(output, ignore)
    return RunResult(code, output, time.monotonic() - started, timed_out, script_errors, engine_errors, warnings)


def ensure_imported(godot: list[str], project: Path, timeout: float = 300.0) -> RunResult | None:
    """Run `--headless --import` once when the project has never been imported.

    A fresh checkout has no `.godot/` cache, so `class_name` types are unknown and every
    script that uses them fails to parse. Returns the import result, or None when the
    cache already exists.
    """
    if (project / ".godot" / "global_script_class_cache.cfg").is_file():
        return None
    return run([*godot, "--headless", "--path", str(project), "--import"], cwd=project, timeout=timeout)


def compile_ignore(patterns: list[str] | None) -> list[re.Pattern[str]]:
    return [re.compile(pattern) for pattern in (patterns or [])]


def main() -> int:
    try:
        print(" ".join(find_godot()))
    except GodotNotFound as exc:
        print(str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
