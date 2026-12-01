# Godot Audio Workflows

Use this reference before generating or integrating audio for a game.

## Audio Planning

Create an audio matrix before generating files:

| Category | Required events | Asset count | Loop? | Bus |
| --- | --- | ---: | --- | --- |
| UI | hover, confirm, cancel, pause, fail | 3-8 | no | UI |
| Movement | jump, dash, boost, landing, drift | 3-10 | sometimes | SFX |
| Interaction | pickup, hit, shield, score, checkpoint | 4-12 | no | SFX |
| Threat | enemy attack, warning, impact, boss cue | 4-12 | no | SFX |
| Ambience | room tone, wind, engines, crowd, weather | 1-4 | yes | Ambience |
| Music | menu, gameplay, boss, win/lose stingers | 1-5 | tracks yes, stingers no | Music |
| Voice | announcer, boss, tutorial, combat barks | optional | no | Voice |

For a first premium pass, fill the rows the game's events actually produce — typically an ambience loop, the core UI actions, and each primary gameplay event.

Music and voice are optional; add a gameplay loop when the genre and pacing benefit from a score, and voice when the design benefits from dialogue or callouts. An explicit no-music or silent brief wins.

## Prompting

Good prompts specify source, transient, tail, mix density, genre, and gameplay use:

```text
short [event] sound for [game genre], [material/source], clear transient, [tail length], no music, no voice, readable under gameplay mix
```

Examples:

- `short shield absorb impact for sci-fi boss fight, glassy plasma hit, bright transient, low sub thump, 0.8s tail, no music, no voice`
- `looping abandoned cathedral ambience for dark fantasy arena, distant wind through stone arches, subtle torch crackle, no melody, seamless loop`
- `tiny premium menu confirm click, soft mechanical latch, warm sparkle tail, no harsh beep`

Avoid prompts that are only mood words (`epic`, `AAA`, `cool`). Name the gameplay event.

## Generation Strategy

- Generate short SFX individually instead of one long mixed file.
- Make loops deliberately with `--loop`; test them looping in the game.
- Avoid music inside SFX prompts unless the user asked for music.
- Keep UI sounds quieter and shorter than gameplay SFX.
- Generate variants for high-frequency events to avoid repetition (3–5 per footstep/hit/pickup), then group them in an `AudioStreamRandomizer`.
- Normalize in the game through bus volumes, not by editing every file manually during early iteration.

## Music Strategy

Default to **`music_v2_5`** (or `music_v2`; **`music_v1` retires January 31, 2027** and is still the server fallback if `model_id` is omitted, so always pass it explicitly). On eligible subscription tiers, `--output-format mp3_48000_192` upgrades music fidelity over `mp3_44100_128`.

Music prompts name genre, tempo (BPM), key instrumentation, energy curve, and the game moment: `tense orchestral boss theme, 140 BPM, low brass ostinato, taiko hits, relentless energy, no intro, loopable, instrumental`. Use `--instrumental` unless the user wants vocals, since vocals compete with SFX and dialogue.

- Gameplay and menu loops: 30–90s. In prompt mode, ask for constant energy with no intro, outro, or fade so the ends meet.
- Stingers (victory, defeat, level-up, boss reveal): 3–8s, not looped.
- Sectioned tracks & seamless loops (`--plan`): `music_v2` and `music_v2_5` support chunk-based `composition_plan` JSONs (up to 30 ordered chunks/sections with `duration_ms`, `positive_styles`, `negative_styles`, and optional audio-reference + "glue" chunks to bridge loop seams cleanly; section durations are strictly enforced by default). Plans also accept `--seed` for reproducible regeneration.
- Intensity layers (explore → combat): generate matching variants from the same prompt with one changed energy term, then crossfade them from game state (two `AudioStreamPlayer`s or `AudioStreamInteractive`/`AudioStreamSynchronized` resources, Godot 4.3+).
- Keep the Music bus below SFX in the mix; duck it under dialogue, and during hitstop or big impacts.

Listen to the loop seam in game before generating variants. If it clicks or jumps, set the stream's `loop_offset` (and trim) on a beat boundary, or crossfade two sources, rather than regenerating blindly.

## Voice Strategy

Use TTS (`eleven_v4` default, or `eleven_v4_turbo` / `eleven_v3` / `eleven_flash_v2_5` / `eleven_multilingual_v2`) when the line can be generated from text and exact acting is less important. With `eleven_v4` and `eleven_v3`, direct performance inline with audio tags (`[whispers]`, `[laughs]`, `[shouts]`, `[sighs]`) rather than using `--style` (the `style` slider is unsupported on `eleven_v4*`). Run `godot_audio_asset.py models` (`GET /v1/models`) to verify available model IDs on your plan.

Use voice-change (`eleven_multilingual_sts_v2`, omitting deprecated `--optimize-streaming-latency`) when:

- The user or agent can record a scratch performance.
- Timing, breaths, laughter, anger, fear, or delivery need to be preserved.
- A boss, announcer, narrator, or character line needs stronger acting than text prompt alone.

Clean noisy scratch recordings with `isolate` before conversion unless `voice-change --remove-background-noise` is sufficient.

Do not generate or convert voices that imply impersonation of a real private person. For characters, describe a fictional voice style or use a licensed/available voice ID.

## Godot Runtime Integration

### Buses

Create the layout in the Audio dock (saved as `default_bus_layout.tres`, project setting `audio/buses/default_bus_layout`) or in code: `Master` ← `Music`, `SFX`, `UI`, `Ambience`, `Voice`. Give `Music` and `Ambience` a `Compressor`/`Limiter` on `Master` so layered loops do not clip, and a low-pass `AudioEffectLowPassFilter` on a duck bus for underwater/pause muffling. Players pick a bus with `player.bus = &"SFX"`. Mute and volume are bus operations (`AudioServer.set_bus_mute(idx, true)`, `set_bus_volume_db(idx, db)`), so one settings screen controls everything. Expose volume sliders in linear space (`linear_to_db(value)`).

### Import settings

- `.ogg`/`.mp3`: select the file → Import dock → **Loop** on for music and ambience, **Loop Offset** for the re-entry point. `.wav`: `Edit → Loop Mode` (forward) with `Loop Begin/End` for sample-accurate loops; WAV also avoids decode latency for tiny UI/SFX.
- Large music stays compressed (ogg/mp3, streamed); short SFX can be WAV (ADPCM compression) for cheap playback.
- Compressed formats add a few ms of latency; keep hit/pickup feedback in WAV or short ogg when feel matters.

### A small audio manager

An autoload with a voice pool keeps `AudioStreamPlayer` creation out of gameplay code, adds pitch variance, handles music crossfade, and cleans up on restart:

```gdscript
extends Node
## Autoload "GameAudio". Bus layout is created on demand so a fresh project works.

const BUSES: Array[StringName] = [&"Music", &"SFX", &"UI", &"Ambience", &"Voice"]
const POOL_SIZE := 16

var rng := RandomNumberGenerator.new()          # seed via seed_run() for deterministic pitch variance
var _pool: Array[AudioStreamPlayer] = []
var _music: Array[AudioStreamPlayer] = []
var _music_active := 0
var _streams: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS     # UI sounds and music survive the pause menu
	_ensure_buses()
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		add_child(player)
		_music.append(player)


func seed_run(value: int) -> void:
	rng.seed = value


func register(id: StringName, path: String) -> void:
	var stream := load(path) as AudioStream
	if stream == null:
		push_error("GameAudio: cannot load %s" % path)   # decode/import failures must be loud
		return
	_streams[id] = stream


func play(id: StringName, bus: StringName = &"SFX", volume_db: float = 0.0, pitch_variance: float = 0.06) -> void:
	var stream: AudioStream = _streams.get(id)
	if stream == null:
		return
	var player := _free_player()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + (rng.randf() - 0.5) * 2.0 * pitch_variance
	player.play()


func play_music(id: StringName, fade: float = 1.2) -> void:
	var stream: AudioStream = _streams.get(id)
	if stream == null:
		return
	var incoming := _music[1 - _music_active]
	var outgoing := _music[_music_active]
	incoming.stream = stream
	incoming.volume_db = -60.0
	incoming.play()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(incoming, "volume_db", 0.0, fade)
	tween.tween_property(outgoing, "volume_db", -60.0, fade)
	tween.chain().tween_callback(outgoing.stop)
	_music_active = 1 - _music_active


func duck(bus: StringName = &"Music", db: float = -9.0, hold: float = 0.35) -> void:
	var idx := AudioServer.get_bus_index(bus)
	var tween := create_tween().set_ignore_time_scale(true)   # real-time, unaffected by hitstop
	tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(idx, v), 0.0, db, 0.05)
	tween.tween_interval(hold)
	tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(idx, v), db, 0.0, 0.4)


func stop_all() -> void:
	for player in _pool:
		player.stop()
	for player in _music:
		player.stop()


func _free_player() -> AudioStreamPlayer:
	for player in _pool:
		if not player.playing:
			return player
	_pool[0].stop()          # steal the oldest-allocated voice rather than allocate
	return _pool[0]


func _ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")
```

Use `AudioStreamPlayer3D` (with `unit_size`, `max_distance`, attenuation, and Doppler) for world-positioned SFX; keep a `rng`-varied pitch the same way. Prefer `AudioStreamRandomizer` resources (random pitch/volume, a stream pool, no immediate repeat) for high-frequency events and let designers tune them in the inspector.

Do not trigger the same high-volume SFX every frame; add cooldowns (`Time`-free: count effect/game time) or a variant pool. Pause/resume audio with the game: music on a `PROCESS_MODE_ALWAYS` node keeps playing in the pause menu on purpose, while gameplay SFX players (default pausable) fall silent when `get_tree().paused` is true. Stop and clear on scene restart (`stop_all()`).

### Web and mobile

Browsers block audio until a user gesture: the first click/touch starts the audio context in Godot's Web export; do not expect a music loop to start at load — show a "Click to start" screen. Mobile may suspend audio on app focus loss; pause music on `NOTIFICATION_APPLICATION_PAUSED`/`FOCUS_OUT` and resume on `FOCUS_IN`.

### Timeline-synced VFX and ability audio

When pairing with `godot-aaa-vfx-builder` multi-phase effects (cast anticipation → release → impact → aftermath), drive audio from the same effect timeline rather than a `Timer`/`create_timer` guess:

- Author discrete short cues per beat (`charge`, `release`, `impact`, `tail`) or one beat-aligned cue sheet (`{ id, at }` entries).
- `VfxEffect` emits `cue_crossed(id)` when `prev_t < cue.at <= curr_t` (`VfxTimeline.collect_crossed_cues`); the game maps ids to `GameAudio.play`.
- On pause, reset, ability switch, or timeline scrub jump (`curr_t < prev_t` or a large `dt`), stop active ability sources and reset the cue cursor so scrubbing never stacks overlapping audio.
- Match hitstop or slow-motion with `pitch_scale = Engine.time_scale` on ability sources and duck ambience/music during major impact frames.

## Runtime failure modes

Ambience or music loops stacking after a pause or restart · audible clicks at a music loop seam (wrong `loop_offset`) · music masking gameplay SFX · Web autoplay blocked because nothing unlocked audio from a user gesture · mute or volume reaching only some buses (a player on the wrong bus name) · import failures swallowed silently (always `push_error` on a null `load`) · `Engine.time_scale` changes making `Timer`-driven audio drift · stream shared by several players with different loop settings · a bus renamed in the layout but not in scripts · `AudioStreamPlayer` freed mid-playback by `queue_free` on its owner (use the pooled manager).
