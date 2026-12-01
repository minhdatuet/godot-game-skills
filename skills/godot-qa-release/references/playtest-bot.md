# Bot Playtest

Automated playtests drive the game through scripted real input and measure whether it actually plays: objective progression, player responsiveness, softlock windows, and error-free runtime. A game that renders beautifully but cannot be progressed by a scripted sweep is not release-ready. Use this for release-ready gameplay claims and difficulty/fairness verification; the capture runner proves the game renders, the bot proves it plays.

## Prerequisites

- The `Diagnostics` autoload publishing frame, score/objective, complete/fail state, and player position through the game's `get_debug_state()`.
- The `TestHooks` autoload bound to the game with at least `seed_run()` and `set_state()` so runs are reproducible (the scaffold ships both; the contract is in `godot-gameplay-systems/references/project-architecture.md`).
- All gameplay randomness routed through `SeededRandom` — otherwise bot metrics are noise.

## Setup

The scaffold ships `tests/bot_playtest.gd`, a `SceneTree` script. Adapt its waypoints and assertions to the game's controls and level layout: an endless runner bot holds forward and switches lanes on a cadence; an arena game sweeps the play space; a tower defense bot places a tower and calls the next wave; a platformer bot walks right and jumps on a cadence.

```bash
python3 <this-skill-dir>/scripts/run_bot_playtest.py <project> --seed 42
# equivalent raw command:
godot --headless --fixed-fps 60 --path <project> -s res://tests/bot_playtest.gd -- --seed=42 --out=res://artifacts/bot-playtest.json
```

`--fixed-fps 60` decouples simulation from wall time so a minute of play finishes in seconds. Inside a `-s` script use `root.get_node_or_null("TestHooks")` (a path relative to `root`, not `/root/TestHooks`) rather than the autoload's global name — the script compiles before autoloads register. The bot presses input **actions** (`Input.action_press`), the same path keyboard, gamepad, and touch use. Game-specific hooks (`set_state("late-wave")`) can set up later states, but separately exercise actual player controls so hooks cannot hide broken input.

## Metrics And What They Mean

- `framesAdvanced` — the loop survived the whole run; a stall here is a crash or frozen loop.
- `distanceTravelled` — input responsiveness; near-zero under held actions means a broken input map or a frozen player.
- `scoreAfter - scoreBefore` and `stepOfFirstScore` — objective progression and how quickly a naive player finds it. If a scripted sweep never scores, the objective is unreachable, unreadable, or broken.
- `softlockWindows` — sampling windows where frames advanced but held input produced neither motion nor progress. Repeated windows indicate stuck-on-geometry, dead input states, or unrecovered fail states.
- Time-to-first-fail (games with fail states) — add a scripted "reckless" run that seeks hazards and assert the fail state triggers and the retry path restores play; a game that cannot be failed has no pressure, and a fail state that cannot be retried is a release blocker.
- Engine errors — `run_bot_playtest.py` fails the run on any `SCRIPT ERROR`/`ERROR:` line printed during it.

## Headless Caveats

- `--headless` uses the dummy rendering and audio drivers: no pixels, no shader compilation, no audio output. Physics, scripts, signals, and input actions all run, which is what the bot needs. Visual and VFX problems need the capture runner.
- Physics under `--fixed-fps` runs with the project's tick rate; check the report's frame count against `physics/common/physics_ticks_per_second` when comparing times.
- Headless timing says nothing about device performance.
- A project that crashes only when rendering will pass the bot; keep both checks.

## Difficulty And Fairness Signals

For games with fail states, run the bot at two skill levels (e.g. reaction delay 0 vs 300 ms between script steps — add an `--reaction-ms=` argument) and compare survival time and score. If the delayed bot survives as long as the fast one, difficulty pressure is decorative; if even the fast script cannot survive the first threat, the opening is unfair. Report both runs when difficulty tuning is in scope.

## Reporting

Include in the QA evidence: the JSON report (frames, score progression, distance, softlock windows, failures), the seed used, and pass/fail per assertion. Report the bot playtest decision like the baseline decision: added / extended / skipped with reason.
