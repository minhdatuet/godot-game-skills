class_name Game
extends Node3D
## Orchestration: builds the arena, owns run state, and fixes the update order
##   input actions -> player physics -> collisions/signals -> game state -> camera/HUD/VFX
## Entities announce events with signals; the game turns them into score,
## feedback, and test-hook state. All randomness goes through `rng`.

signal pickup_collected(index: int)
signal run_completed

const ARENA_HALF_WIDTH := 11.0
const ARENA_HALF_DEPTH := 7.0
const PICKUP_POSITIONS: Array[Vector2] = [
	Vector2(-8.0, -4.0), Vector2(-3.0, -5.0), Vector2(3.0, -4.8), Vector2(8.0, -3.0),
	Vector2(-7.5, 3.5), Vector2(-1.5, 4.7), Vector2(4.5, 3.8), Vector2(8.2, 1.4),
]
const TEST_STATES: PackedStringArray = ["active-play", "complete"]

@export var camera_lag := 0.16

var rng := SeededRandom.new(1)
var score := 0
var elapsed := 0.0
var complete := false
var paused_for_screenshot := false
var reduced_motion := false

var _player: Player
var _pickups: Array[Pickup] = []
var _camera_rig: CameraRig
var _hud: Hud
var _touch: TouchControls
var _anim_time := 0.0


func _ready() -> void:
	InputSetup.ensure_actions()
	_build_environment()
	_build_arena()
	_build_player()
	_build_pickups()
	_build_camera()
	_build_ui()
	_hud.set_target(_pickups.size())
	_camera_rig.snap_to(_player.global_position)
	_register_services()


func _exit_tree() -> void:
	Engine.time_scale = 1.0  # never leave a hitstop behind
	var hooks := get_node_or_null("/root/TestHooks")
	if hooks != null:
		hooks.unbind(self)


# --- frame loop ------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if paused_for_screenshot:
		return
	if not complete:
		elapsed += delta


func _process(delta: float) -> void:
	if paused_for_screenshot:
		return
	# Reduced motion freezes ambient animation time so captures are stable.
	_anim_time += delta
	var anim_time := 0.0 if reduced_motion else _anim_time
	for pickup in _pickups:
		pickup.animate(anim_time)
	_player.update_visuals(anim_time, reduced_motion)
	_camera_rig.update(delta, _player.global_position, camera_lag)
	_hud.update_state(score, _pickups.size(), elapsed, complete)
	if _hud.visible and OS.is_debug_build():
		var diag := get_node_or_null("/root/Diagnostics")
		if diag != null:
			var render: Dictionary = diag.snapshot()["render"]
			_hud.set_debug_text("%d fps | %d draw calls | %d prims" % [
				int(Engine.get_frames_per_second()), int(render["draw_calls"]), int(render["primitives"]),
			])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		_reset_run()


# --- scene construction ----------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#151713")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#f6f1df")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("#151713")
	env.fog_density = 0.012
	env.glow_enabled = true  # Forward+/Mobile; Compatibility ignores it on older versions
	env.glow_hdr_threshold = 1.1
	env.glow_intensity = 0.5
	var world_environment := WorldEnvironment.new()
	world_environment.environment = env
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff1bf")
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	add_child(sun)


func _build_arena() -> void:
	var arena := Node3D.new()
	arena.name = "Arena"
	add_child(arena)

	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_texture = _make_floor_texture()
	floor_material.uv1_scale = Vector3(ARENA_HALF_WIDTH / 2.0, ARENA_HALF_DEPTH / 2.0, 1.0)
	floor_material.roughness = 0.72
	_add_static_box(
		arena, Vector3(ARENA_HALF_WIDTH * 2.0, 0.4, ARENA_HALF_DEPTH * 2.0),
		Vector3(0.0, -0.2, 0.0), floor_material, 1 << 3,  # layer 4 "ground": player does not scan it
	)

	var rail_material := StandardMaterial3D.new()
	rail_material.albedo_color = Color("#d94f35")
	rail_material.roughness = 0.52
	var long_rail := Vector3(ARENA_HALF_WIDTH * 2.0 + 1.0, 0.55, 0.42)
	var short_rail := Vector3(0.42, 0.55, ARENA_HALF_DEPTH * 2.0 + 1.0)
	_add_static_box(arena, long_rail, Vector3(0.0, 0.28, -ARENA_HALF_DEPTH - 0.24), rail_material, 1 << 0)
	_add_static_box(arena, long_rail, Vector3(0.0, 0.28, ARENA_HALF_DEPTH + 0.24), rail_material, 1 << 0)
	_add_static_box(arena, short_rail, Vector3(-ARENA_HALF_WIDTH - 0.24, 0.28, 0.0), rail_material, 1 << 0)
	_add_static_box(arena, short_rail, Vector3(ARENA_HALF_WIDTH + 0.24, 0.28, 0.0), rail_material, 1 << 0)

	var marker_material := StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.albedo_color = Color("#f5ba49")
	var marker := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.68
	torus.outer_radius = 0.72
	marker.mesh = torus
	marker.material_override = marker_material
	marker.position.y = 0.02
	arena.add_child(marker)


func _add_static_box(parent: Node3D, size: Vector3, at: Vector3, material: Material, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	parent.add_child(body)


func _make_floor_texture() -> ImageTexture:
	var size := 256
	var image := Image.create_empty(size, size, true, Image.FORMAT_RGBA8)
	image.fill(Color("#282a24"))
	var grid := Color(0.96, 0.95, 0.87, 0.08)
	for i in range(0, size, 32):
		for j in size:
			image.set_pixel(i, j, image.get_pixel(i, j).blend(grid))
			image.set_pixel(j, i, image.get_pixel(j, i).blend(grid))
	var frame := Color(0.96, 0.73, 0.29, 0.24)
	for i in range(8, size - 8):
		for t in 2:
			image.set_pixel(i, 8 + t, image.get_pixel(i, 8 + t).blend(frame))
			image.set_pixel(i, size - 9 - t, image.get_pixel(i, size - 9 - t).blend(frame))
			image.set_pixel(8 + t, i, image.get_pixel(8 + t, i).blend(frame))
			image.set_pixel(size - 9 - t, i, image.get_pixel(size - 9 - t, i).blend(frame))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _build_player() -> void:
	_player = Player.new()
	_player.name = "Player"
	add_child(_player)


func _build_pickups() -> void:
	for i in PICKUP_POSITIONS.size():
		var pickup := Pickup.new()
		pickup.name = "Pickup%d" % i
		pickup.index = i
		pickup.position = Vector3(PICKUP_POSITIONS[i].x, 0.8, PICKUP_POSITIONS[i].y)
		pickup.collected.connect(_on_pickup_collected)
		add_child(pickup)
		_pickups.append(pickup)


func _build_camera() -> void:
	_camera_rig = CameraRig.new()
	_camera_rig.name = "CameraRig"
	add_child(_camera_rig)


func _build_ui() -> void:
	_hud = Hud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_touch = TouchControls.new()
	_touch.name = "TouchControls"
	add_child(_touch)


# --- gameplay events -------------------------------------------------------

func _on_pickup_collected(pickup: Pickup) -> void:
	if complete:
		return
	score += 1
	_hud.flash_pickup()
	_camera_rig.add_trauma(0.15)
	_player.squash(0.92, 0.14)
	pickup_collected.emit(pickup.index)
	if score >= _pickups.size():
		_complete_run(true)


func _complete_run(feedback: bool) -> void:
	complete = true
	if feedback:
		_camera_rig.punch_fov(6.0)
		_camera_rig.add_trauma(0.4)
	run_completed.emit()


func _reset_run() -> void:
	Engine.time_scale = 1.0
	score = 0
	elapsed = 0.0
	complete = false
	_anim_time = 0.0
	_player.reset()
	for pickup in _pickups:
		pickup.reset(rng.next_float() * TAU)
	_camera_rig.snap_to(_player.global_position)
	_hud.update_state(score, _pickups.size(), elapsed, complete)


# --- test hooks (see src/core/test_hooks.gd) -------------------------------

func _register_services() -> void:
	var hooks := get_node_or_null("/root/TestHooks")
	if hooks != null:
		hooks.bind(self)
	var diagnostics := get_node_or_null("/root/Diagnostics")
	if diagnostics != null:
		diagnostics.provider = get_debug_state


func seed_run(value: int) -> void:
	rng.reseed(value)


func apply_test_state(state_name: String) -> Dictionary:
	if not TEST_STATES.has(state_name):
		return {"error": "Unknown test state: %s (known: %s)" % [state_name, ", ".join(TEST_STATES)]}
	_reset_run()
	if state_name == "complete":
		complete = true  # makes _on_pickup_collected a no-op for these programmatic collects
		for pickup in _pickups:
			pickup.collect(true)
		score = _pickups.size()
		_complete_run(false)
	_hud.update_state(score, _pickups.size(), elapsed, complete)  # _process is frozen while paused
	await get_tree().process_frame
	return {"state": state_name}


func set_paused_for_screenshot(paused: bool) -> void:
	paused_for_screenshot = paused
	_player.frozen = paused


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	_camera_rig.reduced_motion = enabled


func hide_debug_ui(hidden: bool) -> void:
	_hud.set_debug_visible(not hidden and OS.is_debug_build())


func get_debug_state() -> Dictionary:
	var player_position := _player.global_position
	var nearest: Variant = null
	var nearest_distance := INF
	for pickup in _pickups:
		if not pickup.active:
			continue
		var distance := player_position.distance_to(pickup.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = {"x": pickup.global_position.x, "y": pickup.global_position.y, "z": pickup.global_position.z}
	return {
		"frame": Engine.get_process_frames(),
		"elapsed": elapsed,
		"score": score,
		"target_score": _pickups.size(),
		"complete": complete,
		"player": {
			"position": {"x": player_position.x, "y": player_position.y, "z": player_position.z},
			"speed": _player.planar_speed(),
		},
		"nearest_pickup": nearest,
		"seed": rng.get_seed(),
	}
