class_name ProceduralVfxTextures
extends RefCounted
## Shared procedural textures for the VFX shaders: seamless noise, a flowmap
## (normal-map style vector field), smoke puff, star glint, and color ramps.
## Create each ONCE and share it between every effect. Texture sizes follow the
## budget: <= 384 px desktop, <= 256 px mobile.
##
## NoiseTexture2D generates on a worker thread: its image is null for a few
## frames. Await `ready_texture()` before capturing screenshots or baselines.


static func make_noise(seed_value: int, frequency: float = 0.02, size: int = 256,
		noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = noise_type
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.generate_mipmaps = true
	return tex


## Seamless vector field for 2-phase flow advection: sample .rg, remap *2-1.
static func make_flowmap(seed_value: int, size: int = 256) -> NoiseTexture2D:
	var tex := make_noise(seed_value, 0.015, size)
	tex.as_normal_map = true
	tex.bump_strength = 3.0
	return tex


static func ready_texture(tex: NoiseTexture2D) -> void:
	if tex.get_image() == null:
		await tex.changed


## Radial soft puff, alpha = shape (smoke/dust billboards).
static func make_puff(size: int = 128) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.35, Color(1, 1, 1, 0.75))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = size
	tex.height = size
	return tex


## Four-point star glint (sparks, lens flare cards, pickup twinkles).
static func make_star_glint(size: int = 128) -> ImageTexture:
	var image := Image.create_empty(size, size, true, Image.FORMAT_RGBA8)
	var centre := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := (Vector2(x, y) + Vector2(0.5, 0.5) - centre) / (size * 0.5)
			var cross_arm := exp(-absf(d.x) * 28.0) * exp(-absf(d.y) * 2.2) + exp(-absf(d.y) * 28.0) * exp(-absf(d.x) * 2.2)
			var core := exp(-d.length() * 9.0)
			var a := clampf(cross_arm * 0.9 + core, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 1D color ramp: dark rim -> mid body -> hot core. `colors` and `offsets` align.
## HDR (>1.0) ramp colors need `GradientTexture1D.use_hdr = true` (Godot 4.2+).
static func make_ramp(colors: PackedColorArray, offsets: PackedFloat32Array, hdr: bool = true) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.colors = colors
	gradient.offsets = offsets
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	tex.width = 256
	tex.use_hdr = hdr
	return tex


## Convenience palette: three values per effect (dark rim, mid body, hot HDR core).
static func palette_ramp(dark: Color, mid: Color, hot: Color) -> GradientTexture1D:
	return make_ramp(
		PackedColorArray([dark, mid, hot]),
		PackedFloat32Array([0.0, 0.55, 1.0]),
	)
