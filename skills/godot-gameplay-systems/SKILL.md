---
name: godot-gameplay-systems
description: "Build and iterate playable Godot 4 game systems in typed GDScript: starter project scaffold, scene and script architecture, design briefs, core loops, level and encounter design, entities, input map, camera, collision and physics (CharacterBody, RigidBody, Jolt), scoring, objectives, and kinesthetic game feel (hitstop, trauma shake, FOV punch, squash-stretch). Use for first playable slices, new Godot projects, mechanics, physics, and feel; not for custom VFX shaders (godot-aaa-vfx-builder) or art/lighting passes (godot-aaa-graphics-builder)."
---

# Godot Gameplay Systems

Create or evolve a playable Godot game loop with clear ownership, responsive controls, deterministic update order, and a space that shapes player decisions.

Resolve `<this-skill-dir>` and local references from the actual loaded skill file; resolve sibling skills beside it before using runner-discovered alternatives.

## References

| File | Read it when |
| --- | --- |
| `references/project-architecture.md` | starting a project, deciding scene/script/autoload/resource layout, signals vs calls, GDScript pitfalls, the test-hook contract |
| `references/game-feel.md` | tuning feel, juice, impact, hitstop, screenshake, or claiming polished gameplay |
| `references/genre-design.md` | designing levels, arenas, tracks, waves, holes, puzzles, encounters, or difficulty curves |
| `references/physics-and-nodes.md` | adding or changing physics, collision-heavy gameplay, vehicles, rolling balls, character controllers, sensors, moving platforms, layers and masks |

## Start here

```bash
python3 <this-skill-dir>/scripts/create_godot_game.py ./my-game
godot --path ./my-game --import      # first-time asset/script import
godot --path ./my-game               # run the main scene
```

Copies `assets/godot-3d-game/`, rewrites the project name, and gives the game the autoloads the QA runner drives (`Diagnostics`, `TestHooks`, `EvidenceRunner`), a seeded RNG, a keyboard/gamepad/touch input map, and a headless bot playtest. `--force` copies into a non-empty directory, overwriting files that collide with the scaffold and leaving everything else in place. The scaffold targets Godot 4.4+ with the Forward+ renderer; switch renderer in Project Settings (or `rendering/renderer/rendering_method`) deliberately — see `godot-aaa-graphics-builder`. For a 2D game, keep the architecture, autoloads, and hooks and replace the 3D scene with `Node2D`/`CharacterBody2D`; the contract does not change.

## Design first

For broad game creation or a substantial design change, write three short artifacts or update the existing ones. A narrow mechanic fix uses the existing design and preserves unrelated systems:

**Design brief.** Player promise (the fantasy in one sentence) · target feeling · primary verb · secondary verbs · what the player repeats every 5–30 seconds · what changes across 1–5 minutes · how they lose, learn, and restart · what is rewarded and what creates risk · what a better player does differently · how the next decision is communicated · non-goals for this slice.

**Core loop contract.** `Player does [verb] to achieve [objective] while [pressure] creates risk; success gives [reward], failure causes [cost/retry].` Then prove each clause in code: the verb is mapped to a real input action, the objective is visible in world or HUD, pressure exists inside the first playable minute, reward changes state rather than only visuals, failure teaches what happened, and restart is fast enough to invite another attempt.

**Level or encounter plan.** Spatial format · what the camera can and cannot see · player start, first decision, first threat, first reward · landmarks · how challenge escalates every 20–60 seconds or per wave/hole/lap · recovery beats · how hazards are telegraphed · which pieces are modular or parameterized (scenes, `PackedScene` instances, `Resource` data).

"Explore a cool scene" is not a design brief. A brief needs decisions, pressure, feedback, and consequence.

## Build

1. Inspect existing structure: `project.godot` (features, autoloads, input map, layers, renderer), main scene, scripts, signals, groups, UI scenes, diagnostics.
2. Keep small ownership boundaries: `core` (autoloads, hooks), `game` (orchestration), `entities` (scenes + scripts), `systems`, `assets`, `ui`, `tests`. One owner per `.tscn`.
3. Implement in playable increments — input action, state, entity scene, collision, feedback, HUD and audio hooks, diagnostics — so something is playable at every step. Run the game after each increment (`godot --path . --quit-after 120` smoke-runs 120 frames and prints any script errors; `godot-qa-release/scripts/check_project.py` automates import, parse, and smoke).
   Establish one representative encounter at the intended camera scale with the actual hero and feedback before expanding content. Enemy, reward, and prop variety should serve the genre's decisions, not a universal asset quota.
4. Tune feel: movement, acceleration, camera follow and FOV, hitstop, impact feedback, cooldowns, difficulty, restart. Expose tunables as `@export` vars or one tuning `Resource` so they can be live-edited in the Remote inspector.
5. Keep hot paths allocation-light (no per-frame `Array`/`Dictionary` creation, cache `get_node` results with `@onready`, pool bullets and effects) and update order explicit.
6. Route all gameplay randomness through the scaffold's `SeededRandom` so the deterministic test hooks keep working. Never call global `randf()`/`randi()`/`randomize()` in gameplay.

For coordinated work, define input actions, entity scene interfaces, signals, and shared resources before delegating independent modules. Report changed behavior and local checks to the lead, who owns the consolidated verification pass. When a user changes requirements, update the existing brief and pending tasks instead of restarting completed work.

Gameplay code emits typed gameplay signals (cast, impact, pickup, boost, hit, fail); `godot-aaa-vfx-builder` consumes them for layered 3D/optical VFX and `godot-audio-generator` produces the synced runtime audio matrix.

## Stack

Godot 4.4+, typed GDScript (`class_name`, static typing everywhere, `@export`, `@onready`, signals), Forward+ by default. Built-in `Tween`, `AnimationPlayer`/`AnimationTree`, `AudioStreamPlayer`, `NavigationAgent`, `Input` map. Physics engine choice, layers, and collider strategy follow `references/physics-and-nodes.md` — `CharacterBody3D` for steered characters, `RigidBody3D` for simulation, Jolt for heavy 3D. C#/.NET only on request (needs the .NET editor build and breaks Web export on older versions).

## What goes wrong

A static demo instead of a playable loop · mechanics bolted onto a scene that was built first · a core loop described but never proven through real input, pressure, reward, and fail/retry · a track or arena that decorates rather than shapes decisions · an input action that compiles but nothing can trigger (not in the Input Map) · camera and controls that lag or hide the next decision · state changes that never reach UI, audio, or VFX · everything on physics layer 1 · scene-tree lookups by string path scattered through scripts · abstractions built before any mechanic needed them.

## Report

Behavior and controls, the three design artifacts for broad builds, architecture choices and tuned values, changed files, Godot version and renderer, and what you saw when you played it. Note the physics engine, tick rate, layer map, and collider strategy when physics is in scope.
