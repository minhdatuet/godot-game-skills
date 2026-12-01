# Current-Run Evidence

The manifest declares what one verification pass must capture. It checks coverage and file existence, not artistic quality, gameplay correctness, or whether an acknowledged state was implemented faithfully. Inspect the pictures, exercise real input, and check motion when animation matters.

## Declare the Capture Set

Choose states and viewports from the change before capturing. A full desktop/mobile game needs active play in both plus relevant failure, late-game, or stress states. A narrow desktop HUD fix can use only the affected desktop state. Do not drop a required entry because its capture failed. Use a fresh run ID and output directory when code or assets change; never relabel old reports as new evidence.

Write `artifacts/evidence.json` in the game project (the folder that holds `project.godot`):

```json
{
  "version": 1,
  "runId": "pass-1",
  "captures": [
    {
      "mode": "desktop",
      "state": "active-play",
      "report": "artifacts/pass-1/desktop-active-play.json"
    },
    {
      "mode": "mobile",
      "state": "active-play",
      "report": "artifacts/pass-1/mobile-active-play.json"
    }
  ],
  "artifacts": ["assets/models/hero.glb", "artifacts/pass-1/locomotion.avi"]
}
```

`captures` must be nonempty, with distinct viewport/state pairs and report paths. `mode` is `desktop` (1280x720) or `mobile` (844x390 landscape phone; pass `--mobile-size 390x844` for portrait games). `state` is an exact hook state or explicitly `null` for an uncontrolled current-view capture; null does not prove active play or a boss encounter. `artifacts` is optional: declare only files this change actually requires. All relative paths resolve from the game project, not the manifest directory. Absolute paths and spaces are supported; project-relative paths are more portable.

## Capture and Check

From the game project, with a display available (a desktop session, or `xvfb-run -a` on a headless Linux box — Godot's `--headless` mode uses a dummy renderer and cannot produce pixels):

```bash
python3 <godot-qa-release-skill-dir>/scripts/run_godot_evidence.py . \
  --manifest artifacts/evidence.json --seed 42
python3 <director-skill-dir>/scripts/check_evidence.py . --manifest artifacts/evidence.json
```

The runner launches one Godot process per declared capture with `--resolution` for the mode and user arguments after `--`. The `EvidenceRunner` autoload reads them, seeds the game, applies and awaits the state, freezes the simulation, waits for rendered frames, saves the viewport PNG beside the report (same stem, `.png`, screenshots are at viewport pixel size), computes pixel metrics, samples `Performance` monitors, and writes the report. The runner then merges engine stderr/stdout (`ERROR:`, `SCRIPT ERROR:`, `USER ERROR:`, `WARNING:` lines are kept separately) into `consoleErrors` / `pageErrors` and prints one summary line per capture: PASS/FAIL, GPU adapter, pixel metrics, over-budget rows, error counts, and paths.

A named state calls and awaits `TestHooks.set_state(name)`. The hook must finish scene setup and return `{ "state": name }`. Named captures also require `TestHooks.set_paused_for_screenshot(paused)`, which immediately stops simulation and state transitions while rendering continues. The runner freezes immediately after setup, then awaits visual stabilization and rendered frames within a bounded preparation timeout. Missing hooks, unknown states, timeouts, or mismatched acknowledgments fail. Explicit `--seed` likewise requires a working `seed` hook. Implement hooks for real project states instead of faking acknowledgments. The report records `state`, `requestedState`, `appliedState`, and `runId` alongside diagnostics, pixel metrics, and the screenshot path.

The checker reads only declared reports and verifies run ID, mode, state fields, successful non-blank result, absence of recorded errors, and nontrivial artifact files. Historical reports elsewhere are ignored. Motion clips (Movie Maker `.avi`, or a PNG sequence folder summarized by a manifest entry) belong in `artifacts`, but their animation quality still needs visual inspection. Imports, script parses, input tests, audio, collision, exports, and performance require their own observations; this file checker cannot prove those ran.

## Report Shape

```json
{
  "runId": "pass-1", "mode": "desktop", "state": "active-play",
  "requestedState": "active-play", "appliedState": "active-play",
  "screenshotPath": "artifacts/pass-1/desktop-active-play.png",
  "result": {
    "ok": true,
    "metrics": {
      "colorEntropyBits": 5.2, "dominantColorShare": 0.31, "edgeDensity": 0.09,
      "luminance": { "mean": 92.4, "contrast": 143.0 }
    },
    "renderBudget": [
      { "metric": "draw_calls", "value": 212, "budget": 300, "over": false }
    ]
  },
  "gpu": { "adapter": "NVIDIA ...", "renderingMethod": "forward_plus", "softwareRendered": false },
  "diagnostics": { "frame": 61, "score": 0, "fps": 60.0 },
  "consoleErrors": [], "pageErrors": []
}
```

The field names deliberately match across engines so `check_evidence.py` and the scorecard thresholds stay the same.

## Reports and Legacy Use

Put detailed findings in `artifacts/final-evidence.md` and keep the user-facing close-out concise. Markdown artifact links may be absolute or project-relative; use angle brackets for paths with spaces or parentheses, such as `[motion](<artifacts/pass-1/hero motion.avi>)`.

Without `--manifest`, `check_evidence.py --report <report.md>` only checks that cited files exist and cannot prove freshness or capture coverage; add `--manifest` to scope it to the declared set.
