class_name CameraRig
extends Camera3D
## Smoothed follow camera with trauma shake and FOV punch (see
## references/game-feel.md). Shake uses h_offset/v_offset so it never
## accumulates into the follow transform.

const OFFSET := Vector3(0.0, 11.0, 9.0)
const TRAUMA_MAX := 1.0
const TRAUMA_DECAY := 1.4
const MAX_OFFSET := 0.35
const MAX_ROLL := 0.06

var base_fov := 55.0
var reduced_motion := false

var _trauma := 0.0
var _time := 0.0
var _fov_punch := 0.0
var _anchor := Vector3.ZERO
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = 1337
	fov = base_fov
	current = true


func snap_to(target: Vector3) -> void:
	_anchor = target
	_place()


func add_trauma(amount: float) -> void:
	_trauma = minf(TRAUMA_MAX, _trauma + (amount * 0.25 if reduced_motion else amount))


func punch_fov(degrees: float) -> void:
	if reduced_motion:
		return
	_fov_punch = minf(10.0, _fov_punch + degrees)


## `lag` is the follow time constant in seconds.
func update(delta: float, target: Vector3, lag: float) -> void:
	_anchor = _anchor.lerp(target, 1.0 - exp(-delta / maxf(lag, 0.001)))
	_place()
	_apply_shake(delta)
	_apply_fov(delta)


func _place() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var ratio := viewport_size.x / maxf(viewport_size.y, 1.0)
	var spread := clampf(1.6 / ratio, 1.0, 2.4)  # pull back on narrow (portrait) viewports
	global_position = _anchor + OFFSET * spread
	look_at(_anchor + Vector3(0.0, 0.5, 0.0), Vector3.UP)


func _apply_shake(delta: float) -> void:
	_time += delta
	_trauma = maxf(0.0, _trauma - TRAUMA_DECAY * delta)
	if _trauma <= 0.0:
		h_offset = 0.0
		v_offset = 0.0
		return
	var shake := _trauma * _trauma
	var t := _time * 32.0
	h_offset = MAX_OFFSET * shake * _noise.get_noise_2d(t, 0.0)
	v_offset = MAX_OFFSET * shake * _noise.get_noise_2d(t, 100.0)
	rotate_object_local(Vector3.BACK, MAX_ROLL * shake * _noise.get_noise_2d(t, 200.0))


func _apply_fov(delta: float) -> void:
	_fov_punch *= exp(-delta / 0.2)
	if _fov_punch < 0.001:
		_fov_punch = 0.0
	fov = base_fov + _fov_punch
