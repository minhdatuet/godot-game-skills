#!/usr/bin/env python3
"""Capture a declared set of viewport/state pairs from a Godot project.

One Godot process per capture. The project's EvidenceRunner autoload (shipped in
the godot-gameplay-systems scaffold) seeds the game, applies and awaits the named
state, freezes the simulation, saves the viewport PNG, computes pixel metrics and
engine diagnostics, and writes the report. This script launches it, merges engine
console errors into the report, and prints one summary line per capture.

    python3 run_godot_evidence.py ./my-game --manifest artifacts/evidence.json --seed 42
    python3 run_godot_evidence.py ./my-game --state active-play --mobile        # one-off
    python3 run_godot_evidence.py ./my-game --motion --state active-play \\
        --motion-frames 240 --out artifacts/pass-1/locomotion.avi              # Movie Maker

Needs a display. On headless Linux it wraps Godot in `xvfb-run -a`; Godot's own
--headless mode renders nothing and cannot be used for pixels.
Exit 0 when every capture passes, 1 otherwise, 2 for usage/environment errors.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from godot_runner import GodotNotFound, compile_ignore, display_prefix, ensure_imported, find_godot, run

DEFAULT_SIZES = {"desktop": "1280x720", "mobile": "844x390"}


def parse_size(text: str) -> tuple[int, int]:
    try:
        width, height = text.lower().split("x", 1)
        return int(width), int(height)
    except ValueError as exc:
        raise SystemExit(f"Invalid size {text!r}; expected WIDTHxHEIGHT") from exc


def load_manifest(path: Path) -> dict:
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise SystemExit(f"Cannot read manifest {path}: {exc}") from exc
    if not isinstance(manifest, dict) or manifest.get("version") != 1:
        raise SystemExit("Manifest must be an object with version 1")
    if not isinstance(manifest.get("runId"), str) or not manifest["runId"].strip():
        raise SystemExit("Manifest requires a nonempty runId")
    captures = manifest.get("captures")
    if not isinstance(captures, list) or not captures:
        raise SystemExit("Manifest requires a nonempty captures list")
    for index, capture in enumerate(captures):
        if (
            not isinstance(capture, dict)
            or capture.get("mode") not in DEFAULT_SIZES
            or "state" not in capture
            or not (capture["state"] is None or isinstance(capture["state"], str) and capture["state"].strip())
            or not isinstance(capture.get("report"), str)
            or not capture["report"].strip()
        ):
            raise SystemExit(f"capture {index} requires mode desktop|mobile, state string|null, and report path")
    return manifest


def user_args(run_id: str, mode: str, state: str | None, report: Path, args: argparse.Namespace) -> list[str]:
    result = [
        f"--evidence-out={report}",
        f"--evidence-run-id={run_id}",
        f"--evidence-mode={mode}",
        f"--evidence-frames={args.frames}",
    ]
    if state is not None:
        result.append(f"--evidence-state={state}")
    if args.seed is not None:
        result.append(f"--evidence-seed={args.seed}")
    return result


def rel(path: Path, project: Path) -> str:
    try:
        return str(path.resolve().relative_to(project))
    except ValueError:
        return str(path.resolve())


def capture_one(project: Path, godot: list[str], run_id: str, mode: str, state: str | None,
                report: Path, args: argparse.Namespace) -> tuple[bool, str]:
    width, height = parse_size(args.mobile_size if mode == "mobile" else args.desktop_size)
    report.parent.mkdir(parents=True, exist_ok=True)
    if report.exists():
        report.unlink()  # never let a stale report satisfy this run
    shot = report.with_suffix(".png")
    if shot.exists():
        shot.unlink()

    command = [*display_prefix(), *godot, "--path", str(project), "--resolution", f"{width}x{height}",
               "--fixed-fps", "60"]
    if args.rendering_driver:
        command += ["--rendering-driver", args.rendering_driver]
    command += ["--", *user_args(run_id, mode, state, report, args)]
    label = f"{mode}/{state or 'default'}"
    if args.baseline_dir and state is not None:
        baseline = Path(args.baseline_dir).resolve() / f"{mode}-{state}.png"
        command.append(f"--evidence-baseline={baseline}")
        command.append(f"--evidence-threshold={args.threshold}")
        if args.update_baselines:
            command.append("--evidence-update-baseline")

    result = run(command, cwd=project, timeout=args.timeout, ignore=compile_ignore(args.ignore_error))

    data: dict
    try:
        data = json.loads(report.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise ValueError("report is not an object")
    except (OSError, ValueError):
        data = {
            "runId": run_id, "mode": mode, "state": state, "requestedState": state, "appliedState": None,
            "screenshotPath": str(shot), "result": {"ok": False}, "consoleErrors": [], "pageErrors": [],
        }
        data["pageErrors"].append(
            "capture timed out" if result.timed_out else f"Godot exited {result.returncode} without writing a report"
        )

    data["runId"] = run_id
    data["consoleErrors"] = list(data.get("consoleErrors", [])) + result.engine_errors
    data["pageErrors"] = list(data.get("pageErrors", [])) + result.script_errors
    data["consoleWarnings"] = result.warnings
    data["exitCode"] = result.returncode
    data["durationSeconds"] = round(result.seconds, 2)
    data["screenshotPath"] = rel(shot, project)
    report.write_text(json.dumps(data, indent=2), encoding="utf-8")

    metrics = (data.get("result") or {}).get("metrics") or {}
    budget_rows = (data.get("result") or {}).get("renderBudget") or []
    over = [row["metric"] for row in budget_rows if isinstance(row, dict) and row.get("over")]
    gpu = data.get("gpu") or {}
    visual = data.get("visual") or {}
    ok = (
        bool((data.get("result") or {}).get("ok"))
        and not data["consoleErrors"]
        and not data["pageErrors"]
        and shot.is_file()
        and visual.get("ok", True)
    )
    software = " [SOFTWARE RENDERER: fps/perf are not evidence]" if gpu.get("softwareRendered") else ""
    luminance = metrics.get("luminance") or {}
    summary = (
        f"{'PASS' if ok else 'FAIL'} {label}  gpu={gpu.get('adapter', '?')}{software}"
        f"  entropy={metrics.get('colorEntropyBits', float('nan')):.2f}"
        f" dominant={metrics.get('dominantColorShare', float('nan')):.2f}"
        f" edges={metrics.get('edgeDensity', float('nan')):.3f}"
        f" contrast={luminance.get('contrast', float('nan')):.0f}"
        f"  over_budget={','.join(over) or 'none'}"
        f"  errors={len(data['consoleErrors'])}/{len(data['pageErrors'])}"
        + (f"  visual_diff={visual['diffRatio']:.4f}" if "diffRatio" in visual else "")
        + f"  report={rel(report, project)} png={rel(shot, project)}"
    )
    if not ok:
        for line in (data["pageErrors"] + data["consoleErrors"])[:5]:
            summary += f"\n      {line}"
    return ok, summary


def motion_capture(project: Path, godot: list[str], args: argparse.Namespace) -> int:
    if not args.out:
        print("--motion requires --out PATH.avi", file=sys.stderr)
        return 2
    out = Path(args.out)
    out = (out if out.is_absolute() else project / out).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()
    mode = "mobile" if args.mobile else "desktop"
    width, height = parse_size(args.mobile_size if args.mobile else args.desktop_size)
    scratch = out.with_suffix(".motion.json")
    command = [*display_prefix(), *godot, "--path", str(project), "--resolution", f"{width}x{height}",
               "--write-movie", str(out), "--fixed-fps", str(args.motion_fps),
               "--quit-after", str(args.motion_frames), "--",
               *user_args(args.run_id, mode, args.state, scratch, args), "--evidence-motion"]
    result = run(command, cwd=project, timeout=args.timeout, ignore=compile_ignore(args.ignore_error))
    scratch.unlink(missing_ok=True)  # the throwaway report EvidenceRunner writes in motion mode
    ok = out.is_file() and out.stat().st_size > 1024 and not result.script_errors and not result.engine_errors
    seconds = args.motion_frames / max(args.motion_fps, 1)
    print(f"{'PASS' if ok else 'FAIL'} motion {mode}/{args.state or 'default'}  {args.motion_frames} frames "
          f"(~{seconds:.1f}s @ {args.motion_fps} fps)  file={rel(out, project)} "
          f"errors={len(result.engine_errors)}/{len(result.script_errors)}")
    for line in (result.script_errors + result.engine_errors)[:5]:
        print(f"      {line}")
    print("Inspect the clip: frozen rigs, foot sliding, snapping transitions, hit/contact timing, "
          "VFX anticipation -> impact -> aftermath. File existence is not motion quality.")
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Capture declared Godot viewport/state evidence.")
    parser.add_argument("project", help="game project directory (contains project.godot)")
    parser.add_argument("--manifest", help="version 1 capture manifest, relative to the project or absolute")
    parser.add_argument("--state", help="one-off capture of a single named state (omit for the current view)")
    parser.add_argument("--mobile", action="store_true", help="one-off capture at the mobile size")
    parser.add_argument("--run-id", default="adhoc", help="run ID for one-off captures")
    parser.add_argument("--out", help="output path: report .json for one-off captures, .avi for --motion")
    parser.add_argument("--seed", type=int, help="seed passed to TestHooks.seed_run before the state")
    parser.add_argument("--frames", type=int, default=12, help="rendered frames to wait before capturing")
    parser.add_argument("--desktop-size", default=DEFAULT_SIZES["desktop"])
    parser.add_argument("--mobile-size", default=DEFAULT_SIZES["mobile"],
                        help="default is landscape phone 844x390; use 390x844 for portrait games")
    parser.add_argument("--godot", help="Godot binary (else GODOT/GODOT_BIN/PATH)")
    parser.add_argument("--rendering-driver", help="vulkan, opengl3, or d3d12 (passed through)")
    parser.add_argument("--timeout", type=float, default=180.0, help="seconds per capture before it is killed")
    parser.add_argument("--ignore-error", action="append", default=[],
                        help="regex of engine output lines to ignore (repeatable); justify each in the report")
    parser.add_argument("--baseline-dir", help="compare each named state to <dir>/<mode>-<state>.png")
    parser.add_argument("--update-baselines", action="store_true", help="write baselines instead of comparing")
    parser.add_argument("--threshold", type=float, default=0.02, help="max diff-pixel ratio for baselines")
    parser.add_argument("--motion", action="store_true", help="record a Movie Maker clip instead of a still")
    parser.add_argument("--motion-frames", type=int, default=240)
    parser.add_argument("--motion-fps", type=int, default=30)
    args = parser.parse_args(argv)

    project = Path(args.project).expanduser().resolve()
    if not (project / "project.godot").is_file():
        print(f"Not a Godot project (no project.godot): {project}", file=sys.stderr)
        return 2
    try:
        godot = find_godot(args.godot)
        display_prefix()  # fail early with a clear message when no display is possible
    except GodotNotFound as exc:
        print(str(exc), file=sys.stderr)
        return 2

    imported = ensure_imported(godot, project)
    if imported is not None:
        print(f"first run: imported the project in {imported.seconds:.1f}s")

    if args.motion:
        return motion_capture(project, godot, args)

    if args.manifest:
        manifest_path = Path(args.manifest).expanduser()
        manifest_path = manifest_path if manifest_path.is_absolute() else project / manifest_path
        manifest = load_manifest(manifest_path)
        run_id = manifest["runId"]
        plan = []
        for capture in manifest["captures"]:
            report = Path(capture["report"]).expanduser()
            plan.append((capture["mode"], capture["state"], (report if report.is_absolute() else project / report).resolve()))
    else:
        if not args.out:
            default = project / "artifacts" / args.run_id / f"{'mobile' if args.mobile else 'desktop'}-{args.state or 'default'}.json"
            args.out = str(default)
        report = Path(args.out)
        run_id = args.run_id
        plan = [("mobile" if args.mobile else "desktop", args.state, (report if report.is_absolute() else project / report).resolve())]

    failed = 0
    for mode, state, report in plan:
        ok, summary = capture_one(project, godot, run_id, mode, state, report, args)
        print(summary)
        failed += 0 if ok else 1
    print(f"\n{len(plan) - failed}/{len(plan)} captures passed (run {run_id}).")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
