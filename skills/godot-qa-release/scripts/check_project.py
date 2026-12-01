#!/usr/bin/env python3
"""Cheap, headless sanity pass for a Godot project: import, parse, smoke-run.

    python3 check_project.py ./my-game
    python3 check_project.py ./my-game --skip-import --smoke-frames 120

Steps (each prints PASS/FAIL):
  1. version   godot --version, plus the project's declared config/features
  2. import    godot --headless --import   (generates .godot/, imports assets, registers class_names)
  3. parse     godot --headless --check-only --script <each .gd>   (syntax and type errors)
  4. smoke     godot --headless --quit-after N   (loads the main scene, runs N frames)

Headless mode uses a dummy renderer: shaders are NOT compiled and nothing is
drawn, so a green result does not prove materials, shaders, or VFX are valid.
Open the project once in a rendering run (run_godot_evidence.py) for that.
Exit 0 when every step passes, 1 otherwise, 2 for usage/environment errors.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

from godot_runner import GodotNotFound, compile_ignore, find_godot, run

SKIP_DIRS = {".godot", ".git", "addons", "build", "export", "exports", "artifacts"}


def gd_files(project: Path) -> list[Path]:
    found = []
    for path in sorted(project.rglob("*.gd")):
        relative = path.relative_to(project)
        if not any(part in SKIP_DIRS for part in relative.parts):
            found.append(relative)
    return found


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Headless import, parse, and smoke check for a Godot project.")
    parser.add_argument("project")
    parser.add_argument("--godot", help="Godot binary (else GODOT/GODOT_BIN/PATH)")
    parser.add_argument("--skip-import", action="store_true")
    parser.add_argument("--skip-parse", action="store_true")
    parser.add_argument("--skip-smoke", action="store_true")
    parser.add_argument("--smoke-frames", type=int, default=90)
    parser.add_argument("--timeout", type=float, default=300.0)
    parser.add_argument("--ignore-error", action="append", default=[])
    args = parser.parse_args(argv)

    project = Path(args.project).expanduser().resolve()
    project_file = project / "project.godot"
    if not project_file.is_file():
        print(f"Not a Godot project (no project.godot): {project}", file=sys.stderr)
        return 2
    try:
        godot = find_godot(args.godot)
    except GodotNotFound as exc:
        print(str(exc), file=sys.stderr)
        return 2
    ignore = compile_ignore(args.ignore_error)
    failures = 0

    version = run([*godot, "--version"], timeout=30)
    features = re.search(r"^config/features=(.*)$", project_file.read_text(encoding="utf-8"), re.MULTILINE)
    print(f"PASS version  godot {version.output.strip().splitlines()[0] if version.output.strip() else '?'}"
          f"  project features: {features.group(1) if features else 'not declared'}")

    if not args.skip_import:
        import_command = [*godot, "--headless", "--path", str(project), "--import"]
        result = run(import_command, cwd=project, timeout=args.timeout, ignore=ignore)
        bad = result.script_errors + result.engine_errors
        note = ""
        if bad and not result.timed_out:
            # The very first engine launch on a machine can print one-off initialization errors
            # (editor settings do not exist yet). A clean second import means they were noise.
            retry = run(import_command, cwd=project, timeout=args.timeout, ignore=ignore)
            if not (retry.script_errors + retry.engine_errors) and not retry.timed_out:
                result, bad, note = retry, [], "  (clean on retry after first-launch errors)"
        ok = not result.timed_out and not bad
        failures += 0 if ok else 1
        print(f"{'PASS' if ok else 'FAIL'} import   {result.seconds:.1f}s  errors={len(bad)}{note}")
        for line in bad[:8]:
            print(f"      {line}")

    if not args.skip_parse:
        files = gd_files(project)
        parse_failures: list[str] = []
        for relative in files:
            result = run([*godot, "--headless", "--path", str(project), "--check-only",
                          "--script", f"res://{relative.as_posix()}"], cwd=project, timeout=60, ignore=ignore)
            bad = result.script_errors + result.engine_errors
            if bad or result.timed_out or result.returncode not in (0,):
                parse_failures.append(f"{relative}: " + ("; ".join(bad[:2]) or f"exit {result.returncode}"))
        failures += 1 if parse_failures else 0
        print(f"{'FAIL' if parse_failures else 'PASS'} parse    {len(files)} scripts, {len(parse_failures)} with errors")
        for line in parse_failures[:12]:
            print(f"      {line}")
        if parse_failures:
            print("      (a script that names an autoload global can fail --check-only in isolation; "
                  "the smoke run below is authoritative for those)")

    if not args.skip_smoke:
        result = run([*godot, "--headless", "--path", str(project), "--quit-after", str(args.smoke_frames)],
                     cwd=project, timeout=args.timeout, ignore=ignore)
        bad = result.script_errors + result.engine_errors
        ok = not result.timed_out and not bad and result.returncode == 0
        failures += 0 if ok else 1
        print(f"{'PASS' if ok else 'FAIL'} smoke    {args.smoke_frames} frames in {result.seconds:.1f}s  "
              f"exit={result.returncode} errors={len(bad)} warnings={len(result.warnings)}")
        for line in bad[:8]:
            print(f"      {line}")

    print("\nHeadless checks cannot prove shaders compile or that anything renders correctly.")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
