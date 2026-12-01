# Agent Instructions

This repo contains agent workflow assets for Godot 4 game development (GDScript, 2D or 3D). For broad requests to build, upgrade, polish, or finish a Godot game, start from `skills/godot-game-director/SKILL.md` — it routes work across the specialist skills (gameplay, AAA graphics, AAA VFX, UI, debug/profile, QA/release, 3D/image/audio generation). The user should not have to name every specialist skill.

The same ten skills serve Codex, Claude Code, and Antigravity. The user's requested scope, art style, constraints, and prior decisions take precedence over skill defaults. Use the runner's available tools.

## Coordination

- The lead owns scope, shared interfaces (signals, autoloads, resources), integration, and one consolidated verification pass. Delegate independent work when it improves quality or saves time, normally to at most two workers with separate file ownership (one owner per `.tscn`) and explicit outputs. One focused independent review is useful for substantial gameplay, graphics, VFX, or animation changes. Continue directly when delegation tools are unavailable.
- Load specialist skills and their references phase-by-phase as each phase begins rather than dumping every reference upfront; narrow changes load only affected skills and references.
- For substantial builds, keep `artifacts/game-progress.md` current with intent, constraints, engine version and renderer, completed work, pending task IDs/checkpoints, defects, and next actions. Apply user corrections to pending work and preserve completed assets.

## Default Technical Stack

- Godot 4.4+ with typed GDScript; C# only when the project already uses it or the user asks. Run `godot --version` and read `config/features` before assuming an API exists.
- Renderer chosen deliberately: Forward+ (desktop), Mobile (phones), Compatibility (Web, old GPUs). Web export is Compatibility-only.
- Physics: built-in nodes (`CharacterBody`, `RigidBody`, `Area`) with the Jolt engine for heavy 3D; custom overlap math for arcade triggers. See `skills/godot-gameplay-systems/references/physics-and-nodes.md` when physics is in scope.
- Engine facilities over libraries: `Tween`, `AnimationTree`, `GPUParticles3D`, `AudioServer` buses, `Theme`, `MultiMeshInstance3D`.
- No `godot` binary on `PATH`? Check `GODOT`/`GODOT_BIN`, `mise`/`asdf`, or Flatpak before saying so — and never claim scenes were opened, scripts parsed, or shaders compiled without one.

## Quality Bar

The full bar lives in `skills/godot-game-director/SKILL.md`. In short:

- A playable loop comes first — a static scene is not done. Broad game creation starts from a design brief, core loop contract, and level plan.
- The user's own words set the scope. A small arcade game is not a request for the premium pipeline; "premium", "AAA", "polished", "release-ready", or "less basic" is, and at that bar a first playable slice is not finished.
- Premium claims use the 10-category scorecard in `skills/godot-aaa-graphics-builder/references/visual-scorecard.md` with its anchors and the capture runner's measured metrics: no category below 2, average at least 2.3.
- With keys set, premium hero surfaces get generated assets unless the user explicitly chose procedural art or restricted external generation. Run `skills/godot-game-director/scripts/probe_asset_credentials.sh` before assuming anything about keys. Classify failures and recover accepted tasks before falling back; follow `skills/godot-game-director/references/asset-recovery.md`.
- Establish the art direction, camera scale, and representative playable scene before expanding content. Asset counts come from the genre and design brief.
- Generic stat-card HUDs, default grey `BoxMesh`/CSG blockouts, and skyline boxes are prototype placeholders unless the user asked for that style.
- Resize/stretch, and touch input when mobile is a target, belong in the first implementation path, not a final afterthought.

## Evidence

For complete games run `skills/godot-qa-release/scripts/check_project.py` (import, parse, smoke), the bot playtest (`run_bot_playtest.py`), and the capture runner (`run_godot_evidence.py`) for active-play captures on the target viewports with pixel metrics; animated work also needs unpaused motion evidence (Movie Maker). Headless Godot renders nothing — it cannot prove visuals or shader validity. Small edits receive targeted verification; do not repeat unchanged suites without a new concern.

`skills/godot-game-director/scripts/check_evidence.py <project> --manifest <manifest.json>` verifies the declared viewport/state captures from the current run. The format lives in `skills/godot-game-director/references/evidence-manifest.md`. Legacy `--report` checks file existence but cannot prove current-run coverage or visual quality.

## Maintaining this pack

`python3 scripts/validate_skills.py skills` and `python3 -B -m unittest discover -s scripts/tests -p 'test_*.py'` are the offline checks. They use a fake `godot` executable for the QA scripts and static checks for the GDScript; they do not run the engine. After changing the scaffold, VFX kit, or QA scripts, run them against a real Godot (`GODOT=/path/to/godot`): create a project with `create_godot_game.py`, then `check_project.py`, `run_bot_playtest.py`, and `run_godot_evidence.py`, and record the version used.
