# Godot Game Skills

Self-contained Codex, Claude Code, and Antigravity skills for building playable, polished **Godot 4** games (typed GDScript, 2D or 3D). Install the skills, then ask your agent to use `godot-game-director`; the director routes gameplay, graphics, AAA VFX, UI, asset generation, audio, debugging, and release verification without requiring you to choose every specialist skill manually.

This pack is the Godot counterpart of the Three.js game skills it was derived from: the same ten-skill structure, quality bar, scorecard, evidence discipline, and asset-generation pipeline, rebuilt around Godot's engine, tools, and failure modes.

> **Verification status.** Checked against **Godot 4.7.2** (official Linux build, Vulkan/Forward+ on a real GPU): the scaffold imports with no errors, all 18 scripts (scaffold + VFX kit) parse, the headless bot playtest clears the arena (8/8 pickups, 2073 frames), desktop/mobile/`complete` captures pass with deterministic baselines (0.0000 pixel diff on a rerun), Movie Maker motion capture writes a clip, and the VFX kit's shaders compile and render (HDR beam, glow, depth-softened contact, sparks) with no engine errors. The scaffold, the energy and smoke shaders, and the VFX example also loaded without engine errors under the Mobile and Compatibility renderers (not inspected visually). Not yet exercised: Web/Android export, `ImpactPost` and the smoke shader looked at in gameplay, and every API key provider with live credentials (their helpers are covered by offline mocked tests only). The offline suite (`101`+ tests) uses a fake `godot` for the QA scripts.

## What is included

| Skill | Purpose |
| --- | --- |
| `godot-game-director` | entrypoint: scope and quality bar, phase-gated specialist routing, continuity notes, asset recovery, current-run evidence |
| `godot-gameplay-systems` | design brief, core loop, scene/script architecture, input map, camera, physics (CharacterBody/RigidBody/Jolt), game feel; ships a **Godot 4 project scaffold** with test hooks, seeded RNG, touch controls, and a headless bot |
| `godot-aaa-graphics-builder` | WorldEnvironment/lighting, material kits, spatial shaders, MultiMesh/LOD/occlusion, renderer budgets, the 10-category visual scorecard |
| `godot-aaa-vfx-builder` | 5-beat choreography, topology diversity, depth-softened shaders, GPUParticles3D, trails/lightning, optical impact post; ships a **VFX starter kit** (GDScript + `.gdshader`) |
| `godot-game-ui-designer` | Control/Theme/containers, HUD and menus, touch UI, safe areas, gamepad focus |
| `godot-debug-profiler` | symptom matrix, black-screen and null-instance triage, export-only bugs, profiling with `Performance` monitors |
| `godot-qa-release` | headless import/parse/smoke, engine-run viewport captures with pixel metrics, bot playtests, Movie Maker motion capture, baselines, export checks |
| `godot-3d-generator` | Tripo v3 text/image-to-3D, rigging, animation; Godot import, root-motion, and collision guidance; optional **Blender MCP** for cleanup, rig fixes, and GLB export |
| `godot-image-generator` | Gemini 2D assets (concepts, textures, skies, icons, GUI art, sprites) with Godot import settings |
| `godot-audio-generator` | ElevenLabs SFX, music, ambience, voice; AudioServer buses and a pooled audio manager |

## Install

Clone this repo and run the local installer:

```bash
./install.sh --claude        # ~/.claude/skills
./install.sh --codex         # ~/.codex/skills
./install.sh --antigravity   # ~/.gemini/config/skills
./install.sh --all           # Codex and Claude
./install.sh --claude --force   # replace same-named skills
```

Or install with the `skills` CLI once the repo is published (`npx skills add <owner>/godot-game-skills --skill '*' -a claude-code -g -y`). The installer copies `skills/` into the selected agent's skills directory, skips same-named skills unless you pass `--force`, and never removes unrelated skills unless `--prune-managed` is requested.

## Requirements

- **Godot 4.4 or newer** (editor binary) on `PATH`, or `GODOT`/`GODOT_BIN` set, or `--godot` passed to the scripts. Flatpak (`org.godotengine.Godot`) is detected.
- Python 3.10+ for the helper scripts; `uv` for the Gemini image script.
- A display for rendering captures. On headless Linux install `xvfb` (`xvfb-run` is used automatically). Godot's `--headless` flag renders nothing and is only used for import, parse, smoke, and bot runs.
- Export templates for your Godot version if you will export.
- Optional API keys for asset generation (below), and optionally a Blender MCP server (Blender open with its add-on connected) for 3D cleanup and export.

## Use the skills

Open your agent in an empty folder or an existing Godot project and name the director:

```text
Use godot-game-director to build a premium futuristic tower defense game from scratch.
Automatically use the relevant gameplay, graphics, VFX, UI, asset generation, audio,
debug, and QA skills. Build a playable loop first, then iterate until it passes the
import, bot playtest, capture, UI, performance, and export checks.
```

- **Claude Code** reads skills from `~/.claude/skills`; invoke `/godot-game-director` or just name it.
- **Codex** reads `~/.agents/skills` (public install) or legacy `~/.codex/skills`; each skill's `agents/openai.yaml` supplies a display name and `$skill-name` prompt.
- **Antigravity** reads `~/.gemini/config/skills` and workspace `.agents/skills`.

Start a project from the scaffold (the agent does this for you):

```bash
python3 skills/godot-gameplay-systems/scripts/create_godot_game.py ../my-game
godot --path ../my-game --import
godot --path ../my-game
```

## Verifying a game

```bash
S=skills/godot-qa-release/scripts
python3 $S/check_project.py ../my-game                          # import, parse every script, smoke run
python3 $S/run_bot_playtest.py ../my-game --seed 42            # headless scripted-input playtest
python3 $S/run_godot_evidence.py ../my-game --manifest artifacts/evidence.json --seed 42   # captures + metrics
python3 skills/godot-game-director/scripts/check_evidence.py ../my-game --manifest artifacts/evidence.json
python3 $S/run_godot_evidence.py ../my-game --motion --state active-play --out artifacts/pass-1/motion.avi
```

The capture runner launches one Godot process per declared viewport/state pair. The game's `EvidenceRunner` autoload (shipped in the scaffold) seeds the run, applies and awaits the state through the `TestHooks` contract, freezes the simulation, saves the viewport PNG, and computes pixel metrics (color entropy, dominant color share, edge density, luminance contrast) plus `Performance` render budgets. Engine errors are merged into the report. The manifest format and hook contract are in `skills/godot-game-director/references/evidence-manifest.md`. Passing pixels are a floor, not a quality claim: inspect the images, play the game, and watch the motion clips.

## Optional API keys

The core skills work without paid keys. When keys are missing or credits are exhausted, the director continues with procedural/local assets and reports the limitation; temporary failures trigger bounded recovery of the existing job, not a downgrade or a duplicate paid submission. Add keys only when you want generated models, images, or audio. Never commit keys or put them in project files.

| Provider | Skill | Variable | Use cases |
| --- | --- | --- | --- |
| Tripo API | `godot-3d-generator` | `TRIPO_API_KEY` | text/image/multiview to 3D, retexturing, rigging, animation retargeting, decimation, conversion |
| Gemini image API | `godot-image-generator` | `GEMINI_API_KEY` | concepts, image-to-3D inputs, textures, skies, icons, logos, GUI art, sprites |
| ElevenLabs API | `godot-audio-generator` | `ELEVENLABS_API_KEY` | SFX, music, ambience, UI sounds, voice, cleanup |

Set keys in your shell profile (`export TRIPO_API_KEY="..."`), restart the terminal, and check with:

```bash
bash ~/.claude/skills/godot-game-director/scripts/probe_asset_credentials.sh
```

It prints `KEY=SET|MISSING` per provider without printing values.

## Repository layout

- `skills/` — the full public package. Each skill owns its `SKILL.md`, `references/`, `scripts/`, `assets/`, and `agents/openai.yaml`.
- `skills/godot-gameplay-systems/assets/godot-3d-game/` — the project scaffold (autoloads `Diagnostics`, `TestHooks`, `EvidenceRunner`; `SeededRandom`; keyboard/gamepad/touch input; headless bot).
- `skills/godot-aaa-vfx-builder/assets/vfx-kit/` — VFX timeline, effect base class, geometry builders, procedural textures, energy/smoke/impact-post shaders, worked example.
- `skills/godot-aaa-graphics-builder/assets/scorecard-anchors/` — engine-agnostic calibration screenshots for the scorecard.
- `scripts/` — maintainer validation (`validate_skills.py`) and offline tests.

## Maintainer checks

```bash
python3 scripts/validate_skills.py skills
python3 -B -m unittest discover -s scripts/tests -p 'test_*.py'
python3 scripts/check-python-syntax.py $(find . -name "*.py" -not -path "*/.git/*")
```

These do not run Godot. After changing the scaffold, VFX kit, or shaders, run them in a real editor and note the version.

## License

MIT. See [LICENSE](LICENSE). The structure, quality bar, scorecard, and provider helper scripts derive from the MIT-licensed Three.js Game Skills by Majid Manzarpour.
