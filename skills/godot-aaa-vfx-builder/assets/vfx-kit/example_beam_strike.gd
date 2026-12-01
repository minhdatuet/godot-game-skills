class_name ExampleBeamStrike
extends VfxEffect
## Worked example of a layered "linear rail" effect (topology: collimated lance
## + ground lane + muzzle suction ring + impact sparks + pooled light):
##
##   anticipation  muzzle ring sucks inward, faint charge
##   telegraph     ground lane brightens so the player can read the line of fire
##   hold          implosion dip (intensity collapses for ~50-110 ms)
##   payload       beam snaps open at HDR peak, erodes over the sustain
##   aftermath     lane and beam cool; sparks settle
##
## Fire it facing -Z of this node:
##   var strike := ExampleBeamStrike.new()
##   strike.setup(shared)            # shared textures from ProceduralVfxTextures
##   add_child(strike); strike.global_transform = muzzle.global_transform
##   strike.trigger()                # then strike.update(VfxTimeline.real_delta(delta)) each frame
## On `climax`, call your hitstop/shake/ImpactPost and the audio cue.

const SHADER_DIR := "res://src/vfx/shaders/"  # adjust to where you copied the kit
const LENGTH := 14.0

var _shared: Dictionary = {}
var _beam: MeshInstance3D
var _lane: MeshInstance3D
var _muzzle: MeshInstance3D
var _sparks: GPUParticles3D
var _light: OmniLight3D
var _materials: Array[ShaderMaterial] = []


## shared: {"noise": Texture2D, "flow": Texture2D, "ramp": Texture2D}
func setup(shared: Dictionary) -> void:
	_shared = shared
	timeline = VfxTimeline.new(1.4)
	_cues = [
		{"id": "charge", "at": 0.0},
		{"id": "release", "at": timeline.climax_time()},
		{"id": "tail", "at": timeline.duration * timeline.payload_end},
	]


func _build() -> void:
	var energy_shader := load(SHADER_DIR + "vfx_energy.gdshader") as Shader
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var low_end := OS.has_feature("mobile")

	_beam = MeshInstance3D.new()
	_beam.mesh = VfxGeometry.beam(LENGTH, 0.42, 0.14)
	_beam.material_override = _make_material(energy_shader, compat, low_end, 1.4)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)

	_lane = MeshInstance3D.new()
	var lane_mesh := PlaneMesh.new()
	lane_mesh.size = Vector2(1.3, LENGTH)
	_lane.mesh = lane_mesh
	_lane.position = Vector3(0.0, 0.03, -LENGTH * 0.5)
	_lane.material_override = _make_material(energy_shader, compat, low_end, 0.6)
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lane)

	_muzzle = MeshInstance3D.new()
	_muzzle.mesh = VfxGeometry.flat_ring(0.5, 0.62)
	_muzzle.rotation_degrees.x = 90.0  # face the firing direction
	_muzzle.material_override = _make_material(energy_shader, compat, low_end, 0.5)
	_muzzle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_muzzle)

	_sparks = GPUParticles3D.new()
	_sparks.position = Vector3(0.0, 0.2, -LENGTH)
	_sparks.amount = 28
	_sparks.lifetime = 0.7
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.emitting = false
	_sparks.use_fixed_seed = true
	_sparks.seed = rng.randi()
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 1.0, 0.4)
	process.spread = 55.0
	process.initial_velocity_min = 3.0
	process.initial_velocity_max = 8.0
	process.gravity = Vector3(0.0, -9.8, 0.0)
	process.scale_min = 0.5
	process.scale_max = 1.1
	_sparks.process_material = process
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.06, 0.28)
	var spark_material := StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	spark_material.albedo_color = Color(1.0, 0.85, 0.4)
	spark_material.emission_enabled = true
	spark_material.emission = Color(1.0, 0.7, 0.3)
	spark_material.emission_energy_multiplier = 3.0
	spark_mesh.material = spark_material
	_sparks.draw_pass_1 = spark_mesh
	add_child(_sparks)

	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 0.8, -LENGTH + 0.5)
	_light.light_color = Color(1.0, 0.75, 0.4)
	_light.omni_range = 6.0
	_light.light_energy = 0.0   # zero at rest
	_light.shadow_enabled = false
	add_child(_light)

	climax.connect(_on_climax)


func _make_material(shader: Shader, compat: bool, low_end: bool, body_alpha: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("noise_tex", _shared.get("noise"))
	material.set_shader_parameter("flow_tex", _shared.get("flow"))
	material.set_shader_parameter("ramp_tex", _shared.get("ramp"))
	material.set_shader_parameter("use_depth", not low_end)
	material.set_shader_parameter("compat_depth", compat)
	material.set_shader_parameter("body_alpha", body_alpha)
	_materials.append(material)
	return material


func _on_climax() -> void:
	_sparks.restart()
	_sparks.emitting = true


func _apply(t: float, intensity: float, phase: int) -> void:
	var u := t / timeline.duration
	var erosion := timeline.erosion_at(t)
	for material in _materials:
		material.set_shader_parameter("effect_time", t)
		material.set_shader_parameter("erosion", erosion)

	# Muzzle ring: inward suction during anticipation, gone after the climax.
	var suction := 1.0 - VfxTimeline.ease_in_cubic(clampf(u / timeline.anticipation_end, 0.0, 1.0))
	_muzzle.scale = Vector3.ONE * lerpf(0.5, 1.8, suction)
	_materials[2].set_shader_parameter("intensity", intensity * (1.0 if phase <= VfxTimeline.Phase.HOLD else 0.2))

	# Lane: readable telegraph from anticipation through the hold.
	var lane_gain := 0.0
	if phase == VfxTimeline.Phase.TELEGRAPH or phase == VfxTimeline.Phase.HOLD:
		lane_gain = 0.8
	elif phase == VfxTimeline.Phase.PAYLOAD:
		lane_gain = intensity * 0.5
	_materials[1].set_shader_parameter("intensity", lane_gain)

	# Beam: snaps open at the climax (ease-out-expo), then sustains and cools.
	var open := 0.0
	if t >= timeline.climax_time():
		open = VfxTimeline.ease_out_expo((t - timeline.climax_time()) / 0.08)
	_beam.scale = Vector3(1.0, 1.0, maxf(open, 0.001))
	_beam.visible = open > 0.0
	_materials[0].set_shader_parameter("intensity", intensity)

	_light.light_energy = clampf(intensity, 0.0, 3.0) * (4.0 if phase == VfxTimeline.Phase.PAYLOAD else 0.0)
	_sparks.speed_scale = 0.0 if paused else 1.0
