class_name VfxEffect
extends Node3D
## Base class for a signature, multi-layer effect. Subclasses override
## _build() (allocate every mesh/material/particle node ONCE) and
## _apply(t, intensity, phase) (pure function of effect age -> node state).
##
## Contract (see references/vfx-architecture.md):
##   trigger(), update(real_delta), evaluate_at(t) for scrubbing/baselines,
##   set_reduced_motion(), dispose().
## Time is the effect's own clock (accumulated REAL delta), never wall time, and
## randomness comes from `rng` (seeded) -- never randf().

signal beat_reached(phase: int)
signal climax
signal finished
signal cue_crossed(id: String)

var timeline := VfxTimeline.new(1.6)
var rng := RandomNumberGenerator.new()
var reduced_motion := false
var paused := false           # set by the test hook's paused-for-screenshot
var age := 0.0
var active := false

var _built := false
var _last_phase := VfxTimeline.Phase.DONE
var _climax_fired := false
var _cues: Array = []         # [{"id": "charge", "at": 0.0}, ...] for audio sync


func seed_effect(value: int) -> void:
	rng.seed = value


func trigger() -> void:
	if not _built:
		_build()
		_built = true
	age = 0.0
	active = true
	_climax_fired = false
	_last_phase = VfxTimeline.Phase.DONE
	visible = true
	evaluate_at(0.0)
	_emit_cues(-0.0001, 0.0)  # cues authored at t = 0 fire on trigger


## Call every frame with the REAL delta (VfxTimeline.real_delta(delta)).
func update(real_delta: float) -> void:
	if not active or paused:
		return
	var previous := age
	age += real_delta
	if age >= timeline.duration:
		evaluate_at(timeline.duration)
		_finish()
		return
	evaluate_at(age)
	_emit_cues(previous, age)


## Pure evaluation: safe to call with any t (scrubbing, screenshot states).
func evaluate_at(t: float) -> void:
	var intensity := timeline.intensity_at(t)
	var phase := timeline.phase_at(t)
	if phase != _last_phase:
		_last_phase = phase
		beat_reached.emit(phase)
	if not _climax_fired and t >= timeline.climax_time():
		_climax_fired = true
		climax.emit()
	_apply(t, intensity * (0.6 if reduced_motion else 1.0), phase)


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled


func dispose() -> void:
	active = false
	queue_free()


# --- override points ------------------------------------------------------------

func _build() -> void:
	pass


func _apply(_t: float, _intensity: float, _phase: int) -> void:
	pass


# --- internals ------------------------------------------------------------------

func _emit_cues(previous: float, current: float) -> void:
	for id in VfxTimeline.collect_crossed_cues(_cues, previous, current):
		cue_crossed.emit(id)


func _finish() -> void:
	active = false
	visible = false
	finished.emit()
