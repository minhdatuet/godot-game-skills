---
name: godot-qa-release
description: "Verify and release Godot 4 games: headless import, script parse and smoke checks, engine-run viewport captures with pixel metrics and rendering diagnostics, automated bot playtests, Movie Maker motion captures, visual regression baselines, mobile and responsive checks, export presets (desktop, Web, Android), debug gating, and release risk reports."
---

# Godot QA Release

Prove the game works the way a player will meet it, then prepare a shippable export with its known risks.

Resolve `<this-skill-dir>` and local references from the actual loaded skill file; resolve sibling skills beside it before using runner-discovered alternatives. Run the scripts from anywhere; they take the project directory. They need a `godot` binary (`GODOT`/`GODOT_BIN`, `PATH`, or `--godot`); if none exists, say so and do not claim anything was verified.

## References

| File | Read it when |
| --- | --- |
| `references/release-checks.md` | mobile verification, exporting, Web/Android specifics, performance evidence, or release-failure traps |
| `references/visual-test-harness.md` | screenshot baselines, visual regression, motion capture, UI or generated-asset regression protection |
| `references/playtest-bot.md` | release-ready gameplay claims, difficulty and fairness checks, or a loop never driven by scripted input |

## QA pass

For a complete game use the full pass below. For narrow edits select checks covering the affected behavior, states, and target viewports. Reuse valid specialist evidence from the same code revision; the lead owns one consolidated pass. Repeat only after relevant changes, failures, or unresolved concerns. An explicit desktop-only scope does not require adding mobile gameplay.

1. Import, parse, smoke: `python3 <this-skill-dir>/scripts/check_project.py <project>`. Read every printed error; fix script errors before anything visual.
2. Run the game in a real rendering window at least once (`godot --path <project>`), or via the capture runner below, and read the engine output for errors and warnings.
3. Confirm non-blank, visually varied pixels with the capture runner's metrics.
4. Capture active play on each target viewport (desktop and mobile by default), not just the title screen.
5. Exercise the main input, objective progression, fail and retry, and whatever changed most recently. The bot playtest covers the scripted path; try the touch path and a gamepad when they are targets.
6. Check HUD text fit, safe areas, touch targets, and responsive layout at the captured sizes (and at least one odd aspect ratio such as ultrawide or portrait).
7. When audio changed: first-sound behavior, SFX triggers, bus volumes and mute, music/ambience loop start and stop, pause and restart cleanup, import errors.
8. Decide on visual baselines (`references/visual-test-harness.md`). For premium, release-ready, UI-heavy, or generated-asset work they are usually worth it; say so either way.
9. Run the bot playtest for release-ready gameplay claims and report its metrics JSON.
10. When animation or signature multi-phase VFX changed, record an unpaused Movie Maker clip and inspect locomotion, clip transitions, feet, rig deformation, VFX anticipation → impact → aftermath timing, glow readability, and attack/contact sync.

Captures and bots alone do not cover gameplay feel or audio; say what you could not check.

## Capture runner

```bash
python3 <this-skill-dir>/scripts/run_godot_evidence.py <project> --manifest artifacts/evidence.json --seed 42
```

Declare the pass's viewport/state pairs in `artifacts/evidence.json` first, with a fresh run ID; the format and the test-hook contract are in `godot-game-director/references/evidence-manifest.md`. One command captures every declared pair (one Godot process each) and prints one line per capture: PASS/FAIL, GPU adapter, pixel metrics, over-budget rows, error counts, and the report and screenshot paths. Open a report file only when its line needs more detail. Include all requested states; do not remove a failing slot to make the manifest pass. For a one-off check, `--state <name> [--mobile]` captures a single view, and omitting `--state` checks only the current view. The runner needs a display: it uses your session's, or `xvfb-run -a` on headless Linux (Godot's `--headless` flag renders nothing).

The metrics are the Measured Evidence for the visual scorecard in `godot-aaa-graphics-builder/references/visual-scorecard.md`. Over-budget rows need a documented tradeoff, and blank frames, script errors, or engine errors fail the capture. The summary flags a software renderer (llvmpipe/lavapipe/SwiftShader): pixels and logic still count, frame-time numbers do not.

## Release pass

Inspect `project.godot` (name, version, icon, main scene, renderer, stretch settings, physics engine) and `export_presets.cfg` → gate debug UI, F-key shortcuts, verbose logging, and test hooks (`EvidenceRunner`, `TestHooks` autoplay) from the player build → export with `godot --headless --path <project> --export-release "<preset>" <output>` (export templates installed for the exact editor version) → run the exported artifact on the target platform → review pack size and large assets → document the export command, platform assumptions, and residual risks. `references/release-checks.md` has the per-platform traps.

## Report

Lead with the result and unresolved defects. Put the detailed commands, manifest, captures, motion evidence, controls exercised, issues fixed, and export notes in the project's evidence report. Include the baseline decision and bot metrics when in scope. Return the artifact path to the lead; passing pixels and acknowledged state hooks do not establish aesthetic quality or successful gameplay by themselves.
