# Game Feel

Use this reference when a game "works" but does not feel good: the primary verb lands without weight, hits read as bookkeeping, pickups vanish silently. Game feel (juice) is the layer of response, contact feedback, and audio-visual sync that turns correct mechanics into satisfying ones.

Game feel is state communication, not decoration. Apply effects in this order of operations; each layer depends on the one before it:

1. Input latency: the primary verb must produce a visible response within ~100ms. Fix this first; no amount of juice hides a laggy control.
2. Response curves: acceleration, easing, and overshoot on the player's own motion.
3. Contact feedback: what happens at the moment of impact, pickup, or score (flash, squash, hitstop, shake).
4. Camera: shake, kick, FOV punch that amplify contact without hiding the field of play.
5. Audio-visual sync: sound fires on the same frame as the visual, with pitch/volume variance so repeats stay alive.

Readability rule: feedback must clarify game state, never obscure the next decision. If shake, flash, or hitstop hides the thing the player must react to next, it is a bug, not polish. Scale every effect so the strongest events (death, explosion) are unmistakable and the weakest (pickup) stay subtle.

All code below is typed GDScript for Godot 4.4+, dependency-free, and matches the scaffold (`class_name` systems, `SeededRandom`, the `TestHooks` autoload). Engine facilities replace most of what a web game hand-rolls: `Tween` for easing, `Engine.time_scale` for hitstop, `AudioStreamPlayer.pitch_scale` for pitch variance.

## Tweens and Easing

Use `create_tween()` on the node that owns the animation (it dies with the node). The three curves that cover 90% of feel work are `TRANS_QUAD`/`EASE_IN`, `TRANS_CUBIC`/`EASE_OUT`, and `TRANS_BACK`/`EASE_OUT` (the overshoot is the bounce).

```gdscript
func tween_value(from: float, to: float, duration: float, setter: Callable) -> Tween:
	var tween := create_tween()
	tween.tween_method(setter, from, to, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tween
```

Kill or replace a running tween before starting a competing one on the same property (`if _tween: _tween.kill()`), or two tweens fight and the property flickers. Tweens follow `Engine.time_scale` — during hitstop they crawl too. Call `tween.set_ignore_time_scale(true)` (Godot 4.3+) on feedback tweens that must stay live while the world is frozen, or drive them from `_process` with the unscaled delta (`delta / Engine.time_scale`, guarding against zero).

## Trauma-Based Screenshake

Add trauma on events; shake is `trauma²` so small events barely move the camera and big ones snap hard. Trauma decays linearly per second and is hard-capped. Drive the noise from accumulated time through a seeded `FastNoiseLite`, not wall clock or `randf()`.

```gdscript
class_name ShakeRig
extends Node

const TRAUMA_MAX := 1.0
const TRAUMA_DECAY := 1.4        # trauma units per second
const MAX_OFFSET := 0.35         # meters at full shake (h/v_offset on Camera3D)
const MAX_ROLL := 0.08           # radians at full shake

var reduced_motion := false
var _trauma := 0.0
var _time := 0.0
var _noise := FastNoiseLite.new()

func _init() -> void:
	_noise.seed = 1337
	_noise.frequency = 1.0

func add_trauma(amount: float) -> void:
	_trauma = minf(TRAUMA_MAX, _trauma + (amount * 0.25 if reduced_motion else amount))

# Call every frame AFTER the camera rig has written its base transform.
func apply(delta: float, camera: Camera3D) -> void:
	_time += delta
	_trauma = maxf(0.0, _trauma - TRAUMA_DECAY * delta)
	if _trauma <= 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		return
	var shake := _trauma * _trauma
	var t := _time * 32.0
	camera.h_offset = MAX_OFFSET * shake * _noise.get_noise_2d(t, 0.0)
	camera.v_offset = MAX_OFFSET * shake * _noise.get_noise_2d(t, 100.0)
	camera.rotation.z = MAX_ROLL * shake * _noise.get_noise_2d(t, 200.0)
```

`Camera3D.h_offset` / `v_offset` shift the view without disturbing the follow transform, so shake never accumulates. Recommended trauma per event: pickup `0.15`, hit `0.4`, explosion `0.7`. For 2D use `Camera2D.offset` and `rotation`. Reset `rotation.z` when the rig re-derives orientation each frame, or the roll lingers.

## Hitstop

A brief freeze on heavy contact sells weight. Scale simulation time, never stop rendering.

```gdscript
var _hitstop_token := 0

func hitstop(duration_ms: float, scale: float = 0.05) -> void:
	_hitstop_token += 1
	var token := _hitstop_token
	Engine.time_scale = scale
	# 4th argument: ignore_time_scale — the timer must run in REAL time.
	await get_tree().create_timer(duration_ms / 1000.0, true, false, true).timeout
	if token == _hitstop_token:      # a newer hitstop owns the scale now
		Engine.time_scale = 1.0
```

Recommended: 60–90 ms at `0.05` scale on heavy hits only. Without the `ignore_time_scale` flag the timer itself is slowed and the freeze lasts 20× too long. `Engine.time_scale` slows physics ticks, animations, particles, and tweens together, which is usually what you want; keep camera shake, HUD punches, and VFX that must stay live on unscaled time (`set_ignore_time_scale(true)` on tweens; `GPUParticles3D.speed_scale` is separate if you want particles to keep flying). Always restore `1.0` on scene change and on pause — a stuck `Engine.time_scale` is a classic shipped bug. If you need hitstop on only some nodes, scale a per-system `gameplay_delta` instead of the global.

## Squash-and-Stretch

Deform on impact or jump, then overshoot back with `TRANS_BACK`. Preserve volume: when one axis scales by `s`, scale the other two by `1 / sqrt(s)`.

```gdscript
func squash(target: Node3D, squash_y: float = 0.85, duration: float = 0.18) -> void:
	var xz := 1.0 / sqrt(squash_y)
	target.scale = Vector3(xz, squash_y, xz)
	var tween := target.create_tween()
	tween.tween_property(target, "scale", Vector3.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
```

Use ~1.15 stretch on jump takeoff and ~0.9 squash on landing, both returning over ~180 ms. Scale the visual child (a `Node3D` model pivot), never the `CollisionShape3D` or the physics body — non-uniform scale on bodies breaks collision.

## Camera Kick / FOV Punch

An additive FOV bump reads as acceleration or shock. Decay it toward 0 with a ~200 ms time constant.

```gdscript
var base_fov := 62.0
var _fov_punch := 0.0

func punch_fov(degrees: float) -> void:
	_fov_punch = minf(10.0, _fov_punch + degrees)

func _update_fov(delta: float) -> void:
	_fov_punch *= exp(-delta / 0.2)
	if _fov_punch < 0.001:
		_fov_punch = 0.0
	camera.fov = base_fov + _fov_punch
```

Recommended +4..8° on boost, dash, or hit. `Camera3D.fov` takes effect immediately (no projection rebuild). `keep_aspect` decides whether `fov` is vertical or horizontal; check it when tuning for portrait/mobile.

## Impact Flash

Pulse the emission on the hit material and tween it back. The material needs `emission_enabled = true` and a non-black `emission` color.

```gdscript
func flash_hit(material: StandardMaterial3D, peak: float = 2.4, duration: float = 0.22) -> void:
	material.emission_enabled = true
	var base := material.emission_energy_multiplier
	material.emission_energy_multiplier = peak
	var tween := create_tween()
	tween.tween_property(material, "emission_energy_multiplier", base, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
```

Materials are shared resources: flashing a shared material flashes every mesh that uses it. Use `mesh.material_override = material.duplicate()` per instance (or a `ShaderMaterial` with an instance uniform / `set_instance_shader_parameter`) when only one body should flash. For big events (explosion, death) a one-frame full-screen `ColorRect` white flash on a `CanvasLayer` (`mouse_filter = MOUSE_FILTER_IGNORE`, alpha `0.8 → 0` over ~100 ms) works well for lightweight arcade games.

## VFX Choreography Coupling

`game-feel.md` owns **kinesthetic timing and camera/input weight** (hitstop, trauma shake, FOV punch, squash-stretch, rumble, audio ducking). For rich multi-layered effects — socket-anchored anticipation, telegraph geometry, 1–3 frame optical impact frames, radial shockwave refraction, depth-softened particles, and cooling aftermath — emit typed gameplay signals (`cast_started`, `impact`, `aftermath`) and hand off the visual pipeline to `godot-aaa-vfx-builder`:

- Pair **hitstop (60–90 ms)** with its **pre-impact hold + 1–3 frame optical impact frame** and **radial shockwave** so the freeze frames an unmistakable visual peak.
- Drive VFX with an effect clock that ignores `Engine.time_scale` during impact frames/shockwaves while simulation crawls.
- Gate strobing impact frames and heavy camera shake behind `reduced_motion`.

## Pickup Pop

Collected items should pop, rise, and fade rather than blink out.

```gdscript
func play_pickup_pop(node: Node3D) -> void:
	var start_y := node.position.y
	var tween := node.create_tween().set_parallel(true)
	tween.tween_property(node, "scale", Vector3.ONE * 1.6, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "position:y", start_y + 1.2, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "transparency", 1.0, 0.28)   # GeometryInstance3D.transparency
	tween.chain().tween_callback(node.queue_free)
```

`GeometryInstance3D.transparency` fades a mesh without touching its (possibly shared) material. Punch the HUD counter on the same event:

```gdscript
func punch_score(label: Label) -> void:
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2.ONE * 1.2
	label.create_tween().tween_property(label, "scale", Vector2.ONE, 0.12).set_ease(Tween.EASE_OUT)
```

## Rumble

Gamepad and handheld vibration are separate APIs; both are no-ops when unsupported.

```gdscript
func rumble(duration_s: float, weak: float = 0.3, strong: float = 0.6) -> void:
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, weak, strong, duration_s)
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(int(duration_s * 1000.0))
```

Light (0.18 s, 0.3) on pickups, heavy (0.25 s, 0.9) on death or explosion. Respect a settings toggle.

## Audio Feel Coupling

Identical repeated samples feel cheap (the "machine-gun" effect). Vary pitch per playback, keep a short variant pool for frequent events, and duck music/ambience on big impacts.

```gdscript
func play_varied(player: AudioStreamPlayer3D, rng: SeededRandom, base_gain_db: float = 0.0) -> void:
	player.pitch_scale = 1.0 + (rng.next_float() - 0.5) * 0.12   # ±6%
	player.volume_db = base_gain_db
	player.play()

func duck_music(db: float = -9.0, duration: float = 0.35) -> void:
	var bus := AudioServer.get_bus_index("Music")
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(bus, v), 0.0, db, 0.05)
	tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(bus, v), db, 0.0, duration)
```

Godot's `AudioStreamRandomizer` resource (random pitch/volume plus a stream pool) does the same declaratively and is preferred for many variants. Pass the seeded RNG (never `randf()`) for deterministic test runs.

## Tuning Table

Map each event to a full feedback stack. Stronger events get more layers and higher magnitudes.

| Event          | Feedback stack                                                                 |
| -------------- | ------------------------------------------------------------------------------ |
| Pickup         | pickup pop + HUD counter punch + pitch-varied chime + `0.15` trauma            |
| Player hit     | hitstop 70 ms + `0.4` trauma + impact flash + rumble (0.18 s) + HUD pulse      |
| Enemy killed   | hitstop 40 ms + `0.3` trauma + impact flash + pitch-varied boom                |
| Boost / dash   | FOV punch +6° + stretch (1.15) + whoosh + light rumble                         |
| Jump / land    | stretch on takeoff, squash (0.9) on landing + step audio + `0.2` trauma on land |
| Explosion      | hitstop 90 ms + `0.7` trauma + white overlay flash + FOV punch +8° + heavy rumble |

## Anti-Patterns

- Constant camera shake, or shake with no decay: nauseating and it hides the play field.
- Trauma added without the `trauma²` curve or the hard cap: small events feel violent, stacked events fling the camera.
- Hitstop on every minor event: the game feels laggy instead of weighty. Reserve it for heavy contact.
- Hitstop that forgets `ignore_time_scale` on its timer, or never restores `Engine.time_scale` on pause/scene change.
- Feedback that blocks or delays input: never gate the primary verb behind an animation finishing.
- Non-uniform scale on a `CharacterBody3D`/`RigidBody3D` or its `CollisionShape3D` for squash-stretch.
- Flashing a shared material and lighting up every instance.
- Emission flash on a material whose `emission` color is black or `emission_enabled` is false: nothing shows.
- `randf()`, `randi()`, or `Time.get_ticks_msec()` in any gameplay or effect path: it breaks deterministic test hooks and screenshot baselines.

## Determinism

Route **all** randomness — pitch variance, spawn jitter, shake seeds — through `SeededRandom` (`src/utils/seeded_random.gd`), never the global `randf()`/`randi()` (those use the engine's shared RNG, which `seed()` hooks cannot fully control). Drive time-based effects from accumulated game time passed down from `_physics_process`/`_process`, not `Time.get_ticks_msec()`. This keeps the `seed()` and `set_reduced_motion()` test hooks reproducible so visual baselines and bot playtests stay stable.
