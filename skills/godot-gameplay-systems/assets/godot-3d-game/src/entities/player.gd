class_name Player
extends CharacterBody3D
## Steered character. Reads input ACTIONS only, so keyboard, gamepad, and touch
## controls all produce identical behavior. Physics layer 2 ("player"), scans
## layer 1 ("world") so only the arena rails block it.

@export var speed := 5.8
@export var dash_multiplier := 1.75
@export var acceleration := 13.0
@export var turn_rate := 12.0

var frozen := false

var _visual: Node3D
var _squash_tween: Tween


func _ready() -> void:
	collision_layer = 1 << 1
	collision_mask = 1 << 0
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.5
	shape.shape = capsule
	shape.position.y = 0.8
	add_child(shape)

	_build_visual()
	reset()


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color("#f5ba49")
	body_material.roughness = 0.45
	body_material.metallic = 0.1
	var body := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.38
	capsule_mesh.height = 1.4
	body.mesh = capsule_mesh
	body.material_override = body_material
	body.position.y = 0.8
	_visual.add_child(body)

	var visor_material := StandardMaterial3D.new()
	visor_material.albedo_color = Color("#10161a")
	visor_material.emission_enabled = true
	visor_material.emission = Color("#4fe0ff")
	visor_material.emission_energy_multiplier = 1.6
	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.5, 0.16, 0.2)
	visor.mesh = visor_mesh
	visor.material_override = visor_material
	visor.position = Vector3(0.0, 1.05, -0.3)
	_visual.add_child(visor)


func reset() -> void:
	global_position = Vector3.ZERO
	rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	if _visual != null:
		_visual.scale = Vector3.ONE
		_visual.position = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if frozen:
		velocity = Vector3.ZERO
		return
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input_vector.x, 0.0, input_vector.y)
	var target_speed := speed * (dash_multiplier if Input.is_action_pressed("dash") else 1.0)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * target_speed, acceleration * delta)
	velocity = Vector3(horizontal.x, 0.0, horizontal.z)
	move_and_slide()
	global_position.y = 0.0
	if direction.length() > 0.1:
		var target_yaw := atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_rate * delta))


func planar_speed() -> float:
	return Vector3(velocity.x, 0.0, velocity.z).length()


## Idle bob scaled by speed; `reduced` freezes ambient motion for stable pixels.
func update_visuals(elapsed: float, reduced: bool) -> void:
	var ratio := clampf(planar_speed() / maxf(speed, 0.001), 0.0, 1.5)
	_visual.position.y = 0.0 if reduced else sin(elapsed * 9.0) * 0.04 * ratio


func squash(amount: float = 0.85, duration: float = 0.18) -> void:
	if _squash_tween != null:
		_squash_tween.kill()
	var xz := 1.0 / sqrt(amount)  # volume-preserving counter-scale
	_visual.scale = Vector3(xz, amount, xz)
	_squash_tween = create_tween()
	_squash_tween.tween_property(_visual, "scale", Vector3.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
