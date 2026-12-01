# Visual Test Harness

Screenshot baselines are worth adding when the visual state is valuable enough to protect and deterministic enough to compare — not for every prototype.

**Add or extend** when the user asked for premium/AAA/showcase/release-ready quality, when HUD or responsive text fit has regressed before, when imported assets must be proven visible in-game, when a signature scene is worth protecting, or when every release needs desktop/mobile active-play evidence. For a narrow fix, protect the affected state; do not re-run unrelated release coverage just because the existing game is premium.

**Defer** for exploratory prototypes, intentionally random scenes that cannot be seeded quickly, and images dominated by particles or noise where masking would hide the actual assertion. If the only question is "is the frame non-blank", the capture runner's metrics already answer it. Say which way you went and why.

## States worth capturing

Two to five high-value states: `active-play` on desktop (player, objective, threat, reward, HUD all visible), `active-play` on mobile (same at the phone size with touch controls), `pause-or-settings` (layout, safe areas, text fit), `fail-or-retry`, and `hero-asset` (imported or generated asset in real lighting at real camera distance).

Title-only screenshots are only useful when title/menu work is the change.

## Determinism contract

Scaffold games ship a working implementation: `TestHooks` (autoload) calls into `Game.apply_test_state`, `set_paused_for_screenshot`, `set_reduced_motion`, `hide_debug_ui`, and `seed_run`, with a seeded RNG in `src/utils/seeded_random.gd`. Keep the hooks real as the game evolves — the runner fails loudly when a hook is missing or an acknowledgment does not match, because silent no-op hooks capture a live animating scene and then every rerun diffs. Non-scaffold games implement the same contract (see `godot-gameplay-systems/references/project-architecture.md`).

The runner's order is: seed → reduced motion and hide debug UI → apply and await the state → freeze the simulation immediately → wait for rendered frames → read the viewport. Visual hooks must work while paused without a gameplay tick. Stabilize particles and noise (reduced motion should zero shader `TIME` drivers by feeding a fixed uniform instead of the built-in `TIME`), disable camera shake, hitstop, and time-dependent post, and wait for fonts and a few frames. Use fixed viewport profiles (desktop 1280x720, mobile 844x390) and the same renderer and driver for baseline and comparison — a different GPU or driver changes antialiasing and tonemapping slightly.

## Baselines

```bash
# write baselines
python3 <this-skill-dir>/scripts/run_godot_evidence.py <project> --manifest artifacts/evidence.json \
  --seed 42 --baseline-dir tests/baselines --update-baselines
# compare
python3 <this-skill-dir>/scripts/run_godot_evidence.py <project> --manifest artifacts/evidence.json \
  --seed 42 --baseline-dir tests/baselines --threshold 0.02
```

Baselines are PNGs named `<mode>-<state>.png`. The engine compares at 320 px width with a per-channel tolerance of 8/255 and reports `visual.diffRatio`; a state fails when the ratio exceeds `--threshold`. Use a low ratio (0.005–0.02) for stable UI and menu states, a little higher for antialiasing and glow variation across GPUs, never so high that a real layout or asset failure slips through. The downscale hides one-pixel shifts by design; for pixel-exact UI work add a second, tighter run on a cropped state. Review baseline diffs by eye before updating them, and keep baselines out of version control only if they are regenerated in CI on identical hardware.

## Asset visibility

For generated or imported assets, assert the path is loaded (or present in diagnostics), screenshot it in active gameplay rather than a showroom, and check scale, orientation, bounds, material readability, and collision proxy. Provider URLs and API keys stay out of baseline paths and project files.

## Motion Evidence

For substantial animated gameplay, rig, or clip changes, record a short unpaused sequence at the real gameplay camera with Godot's Movie Maker mode:

```bash
python3 <this-skill-dir>/scripts/run_godot_evidence.py <project> --motion --state active-play --seed 42 \
  --motion-frames 240 --motion-fps 30 --out artifacts/pass-1/locomotion.avi
```

This launches `godot --write-movie out.avi --fixed-fps 30 --quit-after 240` (use a `.png` path to write a frame sequence instead). The `EvidenceRunner` applies the seed and state, then enables the autoplay bot in `TestHooks`, which presses real input actions; for combat games extend that bot (or write one in the project) so it triggers attacks. Do not use the paused screenshot hook for this pass. Movie Maker renders deterministically frame by frame, so slow scenes still produce smooth video.

Inspect for frozen rigs, collapsing or stretching limbs, foot sliding relative to world displacement, root-motion double application, snapping transitions, looping attacks, and hit/contact events that disagree with the visible motion. Note animation names, durations, `AnimationTree` state changes, and event times alongside observed defects. Test active movement and interruption through real input, not only a forced pose. Rigid-body-only games need checks of their actual physics/motion, not an invented skeleton audit.

For signature multi-phase VFX (`godot-aaa-vfx-builder`), also record an unpaused cast/trigger sequence and verify anticipation → impact → aftermath readability, glow restraint (no full-screen blowout), clean depth-softened floor/wall contacts, and `set_reduced_motion(true)` impact-frame suppression.

Declare motion files in the current-run capture manifest's `artifacts` list (`godot-game-director/references/evidence-manifest.md`). File existence cannot establish good motion. Keep the detailed visual decision, states covered, commands, paths, thresholds, motion findings, and flake risks in the lead's consolidated evidence artifact.
