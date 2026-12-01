# Debug And Profile Playbook (Godot 4)

Ordered triage for black screens, errors, import and loading failures, physics/animation/input defects, mobile and export-only bugs, and performance work.

## Contents

- Symptom matrix · Triage order · Black or blank screen · Script errors and null instances · Import and resource loading · Audio · Loop, physics, animation · Input and mobile · Export-only and Web · Profiling order · Optimizations · Diagnostics snapshot · Recurring mistakes

## Quick Symptom → Root Cause → First Check

Scan this table before deep debugging — these account for most stubborn Godot failures:

| Symptom | Likely Root Cause | First Check |
| --- | --- | --- |
| Nothing visible, no errors | No current `Camera3D`/`Camera2D`, camera inside geometry, `near`/`far` wrong, node `visible = false`, everything on a hidden layer | Remote scene tree: is a camera `current`? Camera `cull_mask` includes the layer? Print `camera.global_position` and the target's |
| Black screen only on one renderer or GPU | Shader or feature that works in Forward+ but not Mobile/Compatibility (depth-texture reads, SSAO, volumetric fog, instance uniforms, glow) | Run with `--rendering-method gl_compatibility` / `mobile`; read shader compile errors in Output |
| Pure magenta/pink material | Shader compile error or missing texture/material resource | Output panel shader error; re-open the `.gdshader`; check uniform names set from script match |
| `Invalid access to property or key ... on a base object of type 'null instance'` | Node path wrong, `@onready` used before `_ready`, node freed, signal fired after `queue_free` | Print `get_path()`; `is_instance_valid()`; check `_ready` order (children before parents) |
| `Invalid call. Nonexistent function 'x' in base 'y'` | Wrong node type or script not attached; typo; API changed between Godot versions | `print(node.get_script())`, `node.get_class()`; check `config/features` vs editor version |
| `Identifier "TestHooks" not declared` only in `-s` scripts | Script compiled before autoloads registered | Use `root.get_node_or_null("TestHooks")` in SceneTree scripts |
| Input does nothing | Action missing from Input Map, UI control with `MOUSE_FILTER_STOP` swallowing events, wrong `process_mode`, game paused | `InputMap.has_action()`, `Input.is_action_pressed()` in a debug print; check `gui_get_focus_owner()` and the Debugger's Input |
| Pickup/trigger never fires | `Area3D.monitoring` off, collision layer/mask mismatch, shape missing/disabled, body not on any layer, fast body tunneled | Enable Visible Collision Shapes; print layers/masks; `get_overlapping_bodies()` |
| Body jitters or falls through floor | Physics step mismatch, collider scaled non-uniformly, thin collider + fast body, moving a `RigidBody` via `position` | Use `_integrate_forces`/velocity; thicken colliders; enable CCD; Jolt |
| Game stuck in slow motion / frozen after hit | `Engine.time_scale` never restored, tree left paused, awaited timer slowed by time scale | Print `Engine.time_scale`, `get_tree().paused`; use `create_timer(t, true, false, true)` |
| Works in editor, broken in export | Resource referenced only by string path not exported, wrong feature tag, case-sensitive paths, missing export template/renderer | See "Export-only and Web" |
| Capture/FPS is great locally, terrible in CI | Software renderer (llvmpipe/lavapipe/SwiftShader) via `xvfb-run` | Check the report's `gpu.softwareRendered`; use a GPU runner |
| Animation plays but character slides/flips 90° | Imported rig orientation/bind pose mismatch, root motion applied twice, retarget `BoneMap` wrong | Inspect the imported `Skeleton3D` rest pose; check root motion settings (`AnimationTree` root motion track) |
| Memory climbs while playing | Nodes created and never freed (orphans), unfreed tweens/timers, particles/lights instanced per event | `Performance.OBJECT_ORPHAN_NODE_COUNT`, `print_orphan_nodes()`, Debugger Monitors |

## Triage order

1. Reproduce with the exact command the user used (and the exported binary/URL if the report came from an export).
2. Capture the full engine output: `SCRIPT ERROR`, `ERROR:`, `WARNING:` lines with their file:line. The first error is usually the cause; later ones cascade.
3. Confirm the expected project and scene are running (`run/main_scene`, not a stale export or another project's editor).
4. Identify the owning area (`scene tree`, `autoload`, `signals`, `input map`, `physics layers`, `resource/import`, `shader`, `audio bus`, `UI control`, `export preset`).
5. Fix the root cause in the owning area and retest the exact broken path.

`python3 <godot-qa-release-skill-dir>/scripts/check_project.py <project>` gives import, parse, and smoke output in one go for step 2.

## Black or blank screen — check in order

1. **Camera**: exactly one `current` camera in the active `Viewport`; for `SubViewport`s, a camera inside it. `Camera3D` `cull_mask`/`keep_aspect`/`near`/`far` sane; scene content within the frustum at expected scale (units are meters; an imported model at 100× scale is a classic).
2. **Visibility and layers**: `visible`, `visibility_range_*` (HLOD ranges can hide near/far), `layers` vs camera `cull_mask`, `CanvasLayer` order, `transparency = 1.0` left from a fade tween.
3. **Environment**: `Environment.background_mode`, a sky/`WorldEnvironment` present, exposure/`CameraAttributes` not set to extreme values, fog density huge, `tonemap_white` low.
4. **Lights and materials**: any light or ambient source (`PBR` materials are black without light); `light_cull_mask`; material `albedo` alpha and `transparency` mode; `cull_mode` (back faces culled on a flipped mesh); `shading_mode` unshaded to test.
5. **Shaders**: compile errors printed once at first use, `render_mode` combos, `hint_*` textures unsupported on the renderer, NaN/Inf in a glowing shader (guard `pow`/`normalize`).
6. **Viewport/stretch**: `SubViewport.size` non-zero, `render_target_update_mode`, `Window.mode` and `stretch` settings, `scaling_3d_scale` accidentally tiny, `own_world_3d` isolating a viewport from the main world.
7. **Driver**: try another `--rendering-driver` (`vulkan`, `opengl3`, `d3d12`) and `--rendering-method`; update GPU drivers; check the Output for Vulkan validation or device-loss messages.

## Script errors and null instances

Read the error's file:line first. Then: node paths and `@onready` timing (children are ready before parents; autoload `_ready` runs before the main scene's) · freed instances after `await`/deferred calls (`is_instance_valid`) · wrong type assumptions (`as` returns `null` on mismatch) · untyped `Dictionary` values (`:=` on a `Variant` fails; annotate) · signals connected twice (`is_connected`) or to freed targets · `class_name` collisions with built-in classes or autoload names · circular `preload` dependencies (use `load` at runtime) · a script attached to a node of the wrong base type · `await` inside `_ready` of an autoload delaying everything that assumes it ran · integer vs float division (`int / int` truncates) · `Array[Type]` typed-array assignment from an untyped array.

## Import and resource loading

`res://` paths are case-sensitive on exported Linux/Android/Web builds even if the dev machine is not · files missing from the export (loaded via string path or `DirAccess` scans — add include filters, or use `preload`/ExtResource so dependencies are tracked) · `.import` files and `.godot/` are generated: re-run `godot --headless --import` after pulling or adding assets · wrong import preset (a normal map imported as color; mipmaps off on 3D textures; sRGB on data textures) · glTF scale/axis (1 unit = 1 m; forward is -Z) · Draco/Meshopt compressed glTF needs importer support for the version in use · `load()` of a huge resource on the main thread hitches — use `ResourceLoader.load_threaded_request` and poll `load_threaded_get_status` behind a loading screen · duplicated `Resource` instances share edits (`duplicate()` per instance, or `resource_local_to_scene`).

For generated/imported glTF: file size, `res://` casing, scale, pivot, bounds, texture dimensions, material count, animation names, collision proxy — and whether generation download URLs were saved before they expired.

## Audio

Bus layout has the named buses (`Master`, `Music`, `SFX`, `UI`, `Voice`, `Ambience`) and players point at them (`bus` property) · streams imported with loop mode set where needed (`loop` in the `.wav`/`.ogg` import) · `AudioStreamPlayer.playing` after `play()` · SFX triggered by events, not every frame; use a cooldown or a pool/`AudioStreamPlayer` per voice (`max_polyphony`) · music/ambience stop on pause/restart/scene change (a `Node` with `process_mode = ALWAYS` keeps playing in the pause menu) · mute and volume reach every bus (`AudioServer.set_bus_mute`/`set_bus_volume_db`) · Web export requires a user gesture before audio starts · headless runs use a dummy audio driver (silence is expected).

## Loop, physics, animation

`_process` vs `_physics_process` (movement and forces in physics, camera/visuals in process) · delta already scaled by `Engine.time_scale` · more than one script moving the same body · writing `position` on `RigidBody`/`CharacterBody` every frame · layers/masks and `collision_priority` · scaled `CollisionShape3D` (resize the `Shape` resource instead) · `move_and_slide()` parameters (`up_direction`, `floor_snap_length`, `motion_mode` floating vs grounded) · spawn overlap and tunneling (CCD, thicker colliders, Jolt) · `set_deferred` for collision changes during physics callbacks · `AnimationTree` active and `parameters/*` paths correct · `AnimationPlayer` method tracks calling freed nodes · root motion consumed once (either by the tree's root motion or the script, not both) · `Tween` bound to a freed or paused node · restart cleans up entities, signals, timers, tweens, effects, and bodies · imported animation clip names/loop flags.

## Input and mobile

Actions exist and are mapped (keyboard `physical_keycode` vs `keycode` for layouts) · `Input.get_vector` deadzone · focus owner swallowing `ui_*` actions · `MOUSE_FILTER_STOP` on full-screen controls · touch: events by `index`, release on touch-up/cancel/focus loss, `emulate_touch_from_mouse` for desktop testing, `emulate_mouse_from_touch` double-handling · safe area and stretch (`canvas_items` + `expand`) · orientation setting · DPI/content scale making controls tiny · desktop input still working after touch controls were added · UI controls emit actions rather than duplicating simulation rules · gamepad connected/disconnected handling (`Input.joy_connection_changed`).

## Export-only and Web

Release exports strip `print` of debug-only paths nothing, but they change: `OS.is_debug_build()` is false, `assert` is a no-op, exported builds read from the PCK (no directory scanning of `res://` for unimported files) · missing export templates or a template version different from the editor · renderer differences (Web is Compatibility only) · case-sensitive paths · `user://` instead of `res://` for writes · include filters for non-resource files (`*.json`, `*.csv`) · features tags in `OS.has_feature()` (`web`, `mobile`, `template`, `editor`, `debug`, `release`) · Web: serve over HTTP(S) with correct MIME types and, for threaded builds, COOP/COEP headers; audio waits for a user gesture; large `.wasm`/`.pck` need compression; browser tab visibility pauses the loop.

## Profiling order

Measure in an exported release build, or a rendering editor run, when user-facing performance matters. Never `--headless`.

1. Fix the scenario: resolution, 3D scale, MSAA/glow/shadow settings, gameplay state, camera view, device tier, renderer.
2. Baseline with `Performance` monitors (also in the Debugger → Monitors): `TIME_FPS`, `TIME_PROCESS`, `TIME_PHYSICS_PROCESS`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, `RENDER_TOTAL_OBJECTS_IN_FRAME`, `RENDER_TEXTURE_MEM_USED`, `RENDER_VIDEO_MEM_USED`, `OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT`, `MEMORY_STATIC`, `PHYSICS_3D_ACTIVE_OBJECTS`, `PHYSICS_3D_COLLISION_PAIRS`; plus export size and imported model sizes/clips/texture dimensions when generated 3D was added; body/shape/sensor counts and step cost when physics changed.
3. Classify the bottleneck — script CPU (Debugger → Profiler: self time per function; allocation in hot paths, `get_node` in loops, signal storms, per-frame `Array`/`Dictionary`/`Callable` creation) · physics (body count, concave colliders, solver iterations, ticks per second) · GPU draw (draw calls, material/surface count, too many unique meshes, many shadowed lights) · GPU fragment (overdraw, transparent particles, glow, SSAO, volumetric fog, high resolution, MSAA) · GPU vertex (triangles, dense shadows, skinned meshes) · memory/VRAM (textures without compression, huge atlases, unfreed nodes) · load time (synchronous `load`, shader compilation hitches — use ubershaders/`RenderingServer` shader pre-compile, `ResourceLoader` threading).
4. Apply one optimization, re-measure the same scenario, then check for visual and playability regression.

The editor's Visual Profiler (GPU timings per pass) and the viewport Debug Draw modes (Overdraw, Wireframe, Lighting, Unshaded) answer the GPU questions.

## Optimizations, roughly in order of payoff

`MultiMeshInstance3D` for repeated detail · shared meshes/materials/textures · object pools for effects, bullets, pickups, debris (disable with `process_mode = DISABLED` + `visible = false`) · visibility ranges, mesh LOD, occlusion culling, `custom_aabb` · resolution scale (`scaling_3d_scale`/FSR) or adaptive quality · cheaper shadows (fewer casters, smaller atlas, tighter `directional_shadow_max_distance`, PSSM 2 splits, baked `LightmapGI`) · fewer post effects (SSAO/SSIL/volumetric fog/glow levels/DOF) · VRAM-compressed textures with mipmaps · no per-frame allocations, `get_node` calls, or string building · move heavy logic off `_process` (timers, signals, `set_process(false)` on idle nodes) · simpler colliders, sleeping bodies, collision layers, fewer `Area3D` monitors · `RenderingServer` direct draws for thousands of simple objects · explicit freeing of nodes and resources; threaded loading behind a loading screen.

Before deleting hero readability, try `godot-3d-generator` face limits, `smart_low_poly`, conversion, or a lower texture quality variant.

## Diagnostics snapshot

The scaffold's `Diagnostics` autoload returns one dictionary the capture runner and bot read:

```gdscript
Diagnostics.snapshot()
# {
#   frame, elapsed, score, complete, player: {position, speed}, ...game state...,
#   fps, engine_frame, time_scale,
#   render: {draw_calls, primitives, objects, texture_mem_mb, buffer_mem_mb, video_mem_mb},
#   scene: {nodes, orphan_nodes, objects},
#   physics: {active_3d, pairs_3d, islands_3d},
#   memory: {static_mb}
# }
```

Physics-heavy games add engine name, tick rate, body/shape/sensor/CCD counts. Keep the snapshot cheap (no per-frame allocation in `_process`; call it on demand).

## Recurring mistakes

Guessing without reproducing · profiling the editor instead of an export · stripping visual detail before checking resolution scale, post effects, shadows, instancing, culling · patching UI layout when the stretch/camera setup is the real bug · adding mobile controls without testing release/cancel and safe areas · ignoring `WARNING:` lines that predict the bug · trusting a headless pass for anything visual · mutating shared resources · shipping an imported model without checking scale, pivot, collision, clips, texture memory, or mobile cost · assuming a shader that compiled in Forward+ works on Compatibility.
