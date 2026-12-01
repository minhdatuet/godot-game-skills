class_name Pickup
extends Area3D
## Collectible. Physics layer 3 ("pickup"), scans layer 2 ("player"). Emits
## `collected` once; the game owns scoring and feedback.

signal collected(pickup: Pickup)

var index := 0
var active := true

var _visual: Node3D
var _ring: MeshInstance3D
var _core: MeshInstance3D
var _phase := 0.0
var _pop_tween: Tween


func _ready() -> void:
	collision_layer = 1 << 2
	collision_mask = 1 << 1
	monitorable = false  # we only need to detect the player

	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.6
	shape.shape = sphere
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)

	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#f5ba49")
	gold.emission_enabled = true
	gold.emission = Color("#f5ba49")
	gold.emission_energy_multiplier = 1.4
	gold.roughness = 0.3
	gold.metallic = 0.6

	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.48
	_ring.mesh = torus
	_ring.material_override = gold
	_ring.rotation_degrees.x = 90.0  # stand the ring upright so it reads from the camera
	_visual.add_child(_ring)

	_core = MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.2
	core_mesh.height = 0.4
	_core.mesh = core_mesh
	_core.material_override = gold
	_visual.add_child(_core)

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if active and body is Player:
		collect()


## `instant` skips the pop animation (test states that must be stable at once).
func collect(instant: bool = false) -> void:
	if not active:
		return
	active = false
	set_deferred("monitoring", false)
	if _pop_tween != null:
		_pop_tween.kill()
	if instant:
		visible = false
		collected.emit(self)
		return
	_pop_tween = create_tween().set_parallel(true)
	_pop_tween.tween_property(_visual, "scale", Vector3.ONE * 1.6, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_visual, "position:y", 1.2, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_ring, "transparency", 1.0, 0.28)
	_pop_tween.tween_property(_core, "transparency", 1.0, 0.28)
	_pop_tween.chain().tween_callback(func() -> void: visible = false)
	collected.emit(self)


func reset(phase: float) -> void:
	if _pop_tween != null:
		_pop_tween.kill()
	active = true
	visible = true
	_phase = phase
	set_deferred("monitoring", true)
	_visual.scale = Vector3.ONE
	_visual.position = Vector3.ZERO
	_ring.transparency = 0.0
	_core.transparency = 0.0
	animate(0.0)


## `elapsed` is accumulated game time (0 under reduced motion), never wall clock.
func animate(elapsed: float) -> void:
	if not active:
		return
	_visual.rotation.y = _phase + elapsed * 1.8
	_visual.position.y = sin(elapsed * 2.4 + _phase) * 0.12
