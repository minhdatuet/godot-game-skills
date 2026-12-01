class_name ImpactPost
extends CanvasLayer
## Full-screen optical impact pass controller (shockwave, impact frame, wash).
## Add one to the scene, call the trigger_* methods from gameplay events, and
## call tick(real_delta) every frame with the REAL (unscaled) delta so the pass
## keeps animating during hitstop. The ColorRect is hidden when nothing is
## active, so the idle cost is zero.

const SHADER_PATH := "res://src/vfx/shaders/impact_post.gdshader"  # adjust to where you copied the kit

var reduced_motion := false

var _rect: ColorRect
var _material: ShaderMaterial
var _shock_age := -1.0
var _shock_duration := 0.6
var _shock_max_radius := 1.2
var _shock_strength := 0.04
var _frame_frames_left := 0
var _wash_age := -1.0
var _wash_duration := 0.25
var _wash_peak := 0.5


func _ready() -> void:
	layer = 20
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	_rect.visible = false
	add_child(_rect)


## World-space shockwave origin; falls back to screen centre when off-screen.
func trigger_shockwave(world_position: Vector3, camera: Camera3D, strength: float = 0.04, duration: float = 0.6) -> void:
	var size := get_viewport().get_visible_rect().size
	var uv := Vector2(0.5, 0.5)
	if not camera.is_position_behind(world_position):
		uv = camera.unproject_position(world_position) / size
	_material.set_shader_parameter("shock_center", uv)
	_material.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_shock_strength = strength * (0.4 if reduced_motion else 1.0)
	_shock_duration = duration
	_shock_age = 0.0
	_rect.visible = true


## 1-3 frames of stark contrast at the climax. Suppressed in reduced motion.
func trigger_impact_frame(frames: int = 2) -> void:
	if reduced_motion:
		return
	_frame_frames_left = clampi(frames, 1, 3)
	_material.set_shader_parameter("impact_frame", 1.0)
	_rect.visible = true


func trigger_wash(color: Color, peak: float = 0.5, duration: float = 0.25) -> void:
	_material.set_shader_parameter("wash_color", color)
	_wash_peak = peak * (0.5 if reduced_motion else 1.0)
	_wash_duration = duration
	_wash_age = 0.0
	_rect.visible = true


func clear() -> void:
	_shock_age = -1.0
	_wash_age = -1.0
	_frame_frames_left = 0
	_material.set_shader_parameter("shock_strength", 0.0)
	_material.set_shader_parameter("impact_frame", 0.0)
	_material.set_shader_parameter("wash_amount", 0.0)
	_rect.visible = false


func tick(real_delta: float) -> void:
	var active := false

	if _shock_age >= 0.0:
		_shock_age += real_delta
		var k := _shock_age / maxf(_shock_duration, 0.001)
		if k >= 1.0:
			_shock_age = -1.0
			_material.set_shader_parameter("shock_strength", 0.0)
		else:
			var spread := VfxTimeline.ease_out_expo(k)
			_material.set_shader_parameter("shock_radius", spread * _shock_max_radius)
			_material.set_shader_parameter("shock_width", lerpf(0.05, 0.14, k))
			_material.set_shader_parameter("shock_strength", _shock_strength * (1.0 - k))
			_material.set_shader_parameter("aberration", 0.0 if reduced_motion else 0.25 * (1.0 - k))
			active = true

	if _frame_frames_left > 0:
		_frame_frames_left -= 1
		if _frame_frames_left == 0:
			_material.set_shader_parameter("impact_frame", 0.0)
		else:
			active = true

	if _wash_age >= 0.0:
		_wash_age += real_delta
		var w := _wash_age / maxf(_wash_duration, 0.001)
		if w >= 1.0:
			_wash_age = -1.0
			_material.set_shader_parameter("wash_amount", 0.0)
		else:
			_material.set_shader_parameter("wash_amount", _wash_peak * (1.0 - VfxTimeline.ease_out_cubic(w)))
			active = true

	_rect.visible = active
