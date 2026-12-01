#!/usr/bin/env python3
"""Run the project's headless bot playtest and report its metrics.

    python3 run_bot_playtest.py ./my-game --seed 42
    python3 run_bot_playtest.py ./my-game --script res://tests/bot_playtest.gd --out artifacts/bot.json

Launches `godot --headless --fixed-fps 60 -s <script> -- --seed=N --out=PATH`,
prints the bot's JSON report, and fails when an assertion failed, the process
crashed or timed out, or the engine printed script/engine errors during the run.
Headless mode renders nothing, so this proves the game PLAYS, not that it looks
right; pair it with run_godot_evidence.py for pixels.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from godot_runner import GodotNotFound, compile_ignore, ensure_imported, find_godot, run


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Run a Godot headless bot playtest.")
    parser.add_argument("project", help="game project directory (contains project.godot)")
    parser.add_argument("--script", default="res://tests/bot_playtest.gd")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--out", default="artifacts/bot-playtest.json", help="report path (project-relative or absolute)")
    parser.add_argument("--godot", help="Godot binary (else GODOT/GODOT_BIN/PATH)")
    parser.add_argument("--timeout", type=float, default=300.0)
    parser.add_argument("--ignore-error", action="append", default=[])
    args = parser.parse_args(argv)

    project = Path(args.project).expanduser().resolve()
    if not (project / "project.godot").is_file():
        print(f"Not a Godot project (no project.godot): {project}", file=sys.stderr)
        return 2
    try:
        godot = find_godot(args.godot)
    except GodotNotFound as exc:
        print(str(exc), file=sys.stderr)
        return 2

    imported = ensure_imported(godot, project)
    if imported is not None:
        print(f"first run: imported the project in {imported.seconds:.1f}s")

    out = Path(args.out)
    out = (out if out.is_absolute() else project / out).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()

    command = [*godot, "--headless", "--fixed-fps", "60", "--path", str(project), "-s", args.script,
               "--", f"--seed={args.seed}", f"--out={out}"]
    result = run(command, cwd=project, timeout=args.timeout, ignore=compile_ignore(args.ignore_error))

    try:
        report = json.loads(out.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        report = None

    problems: list[str] = []
    if result.timed_out:
        problems.append(f"timed out after {args.timeout:.0f}s")
    if report is None:
        problems.append("the bot wrote no report")
    elif not report.get("passed"):
        problems.extend(f"bot assertion failed: {failure}" for failure in report.get("failures", ["unknown"]))
    if result.returncode != 0 and not result.timed_out:
        problems.append(f"Godot exited {result.returncode}")
    problems.extend(result.script_errors + result.engine_errors)

    if report is not None:
        print(json.dumps(report, indent=2))
    print(f"seed={args.seed} duration={result.seconds:.1f}s report={out}")
    if problems:
        print("FAIL bot playtest:")
        for problem in problems[:12]:
            print(f"  - {problem}")
        return 1
    print("PASS bot playtest")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
