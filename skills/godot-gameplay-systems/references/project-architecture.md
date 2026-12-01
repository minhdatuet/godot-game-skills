# Project Architecture (Godot 4)

How the scaffold is laid out and why. Adapt it; do not fight it without a reason.

## Layout

```text
project.godot                 scenes/main.tscn
src/core/diagnostics.gd       (autoload) engine + game metrics snapshot
src/core/test_hooks.gd        (autoload) deterministic test hook contract
src/core/evidence_runner.gd   (autoload) engine-side capture driver (inert unless asked)
src/core/input_setup.gd       registers input actions in code
src/game/game.gd              orchestration: scene build, update order, state
src/entities/{player,pickup}.gd
src/systems/{camera_rig,hud,touch_controls}.gd
src/utils/seeded_random.gd
tests/bot_playtest.gd         headless scripted-input playtest
```

Principles: **scenes are the unit of reuse, scripts own behavior, signals carry events up, calls go down.** A parent may call methods on its children; a child announces what happened with a signal and never reaches for its parent or siblings by path. Cross-cutting services are autoloads; anything else is a node in the scene or a `RefCounted`/`Resource`.

## Scenes vs code-built nodes

The scaffold builds most nodes in code so a single script is readable end to end and there are no scene files to merge. For a real game prefer authored `.tscn` scenes for entities (player, enemy, pickup, props) so artists and designers can edit them, and keep `game.gd` as orchestration. Rules of thumb: instance scenes with `preload("res://...tscn")`/`load` and `instantiate()`; give nodes **unique names** (`%Name`) or `@export var node: Node` references instead of fragile `$A/B/C` paths; keep a scene's root type matching its role (`CharacterBody3D` for a mover, `Area3D` for a trigger).

## Autoloads

Use few. Good autoloads: audio manager, settings, scene transition, diagnostics/test hooks. Bad autoloads: global mutable game state that any node mutates. Autoload names are globals inside scripts, but a `-s` SceneTree script (like the bot) compiles before autoloads register, so it must use `root.get_node_or_null("TestHooks")` (relative to `root`; absolute `/root/...` paths fail before the root is in the tree). Prefer that form in any script that may run under `--script`.

## Signals and typed events

Declare typed signals (`signal picked_up(index: int, position: Vector3)`), connect with `signal.connect(callable)`, and disconnect or let the emitter be freed. Gameplay emits; HUD, audio, VFX, and game state subscribe. An event bus autoload is fine for a few global events (`pickup_collected`, `player_hit`, `run_failed`); do not funnel everything through it.

## Resources for data

Tuning values, enemy stats, wave tables, and ability definitions are `Resource` subclasses (`class_name EnemyDef extends Resource`, `@export` fields) saved as `.tres`. They are editable in the inspector, diffable in git, and shareable across instances. Duplicate (`duplicate()`) a resource before mutating it per instance, or you mutate the shared one.

## Update order

`_unhandled_input`/`Input` action state → `_physics_process` (movement, forces, collisions via signals) → game state transitions → `_process` (camera follow, VFX, UI refresh) → render. Pick one place per concern; do not move one body from two scripts. For time effects that must pause with the game use `process_mode` (`PROCESS_MODE_PAUSABLE` default); UI that must run while paused uses `PROCESS_MODE_ALWAYS`.

## Input

Define every verb as an **input action** (`move_left`, `move_right`, `move_forward`, `move_back`, `dash`, `pause`, `restart`). Read with `Input.get_vector(...)`, `Input.is_action_pressed`, `Input.is_action_just_pressed`. Touch controls call `Input.action_press(name, strength)` / `action_release`, so keyboard, gamepad, and touch drive identical code paths. Scripts never read `InputEventKey` directly except for rebinding UI. The scaffold registers actions in code (`input_setup.gd`) so the contract is visible and testable; projects may move them to Project Settings → Input Map.

## The test-hook contract

`TestHooks` exposes (all must be real, not stubs):

| Method | Meaning |
| --- | --- |
| `seed_run(value: int)` | reseed the game's `SeededRandom` (also `seed()` for the global RNG as a belt-and-braces measure) |
| `set_state(name: String) -> Dictionary` | enter a named state (`"active-play"`, `"complete"`, plus project states) and return `{"state": name}`; throw/return `{"error": ...}` for unknown names |
| `set_paused_for_screenshot(paused: bool)` | freeze simulation and transitions while rendering continues |
| `set_reduced_motion(enabled: bool)` | stop ambient animation, shake, and strobing so pixels are stable |
| `hide_debug_ui(hidden: bool)` | hide dev overlays |

The game registers itself with `TestHooks.bind(game)`. `Diagnostics.provider` is a `Callable` returning the game's debug dictionary (frame, score, player, state). The QA skill's `EvidenceRunner` and `bot_playtest.gd` use only these.

## GDScript pitfalls worth checking before reporting done

- Missing type annotations on `var`/params/returns hide bugs: write `var x: float`, `func f(a: int) -> void`. `:=` infers; it fails on `Variant` sources (e.g. `get_meta`, untyped `Dictionary` reads) — annotate those explicitly.
- `await` in a function makes it a coroutine; callers that ignore the result continue immediately. Do not `await` inside `_ready` of an autoload and expect later nodes to wait.
- `@onready` vars are null before `_ready`; do not touch them in `_init`.
- Freed nodes: check `is_instance_valid(node)` before use after any `await` or deferred call.
- `queue_free()` is deferred to end of frame; a "freed" pickup can still emit overlap signals that frame. Guard with a `collected` flag.
- Changing physics state inside a physics callback: use `set_deferred`/`call_deferred`.
- Tweens created with `create_tween()` are bound to the creating node; they stop when it is freed or paused.
- Integer division: `int / int` is integer division with a warning; write `float(a) / b`.
- `Engine.time_scale` is global; restore it on pause and scene change.
- Signals connected with a lambda capture variables by value at connect time and can leak; prefer named methods for long-lived connections.
