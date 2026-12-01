# Shader Cookbook (Godot 4 `.gdshader`)

Proven patterns for materials, skies, stylized surfaces, and post. The snippets follow the documented Godot 4 shading language; **compile each one in the editor (or a rendering run) once before relying on it** — shader errors only surface when a rendering driver compiles them, never in `--headless` runs. Renderer notes are marked where Forward+, Mobile, and Compatibility differ.

## Ground rules

- Prefer the built-in `StandardMaterial3D` (it already does PBR, triplanar, rim, clearcoat, emission, vertex color, alpha, refraction) and add a `ShaderMaterial` only when the built-in cannot express the effect. Convert a material to a shader (`Material → Convert to ShaderMaterial`) to start from its generated code.
- Expose artist-tunable values as `uniform`s with hints (`: source_color`, `: hint_range(a, b)`); colors that are authored in sRGB need `source_color`.
- **Do not drive animation from the built-in `TIME`** for anything that must be deterministic or pausable. `TIME` keeps running during pause, hitstop-free screenshots, and tests. Use a global shader parameter instead:

```gdscript
# once, at startup (or declare `shader_globals` in Project Settings)
RenderingServer.global_shader_parameter_add("fx_time", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
# every unpaused, unreduced-motion frame
RenderingServer.global_shader_parameter_set("fx_time", game_anim_time)
```
```glsl
global uniform float fx_time;   // use instead of TIME
```

- Guard math that can produce NaN/Inf: `pow(max(x, 1e-4), p)`, `normalize(v + vec3(1e-5))`, `x / max(y, 1e-4)`. A NaN in a glowing pixel can smear across the glow chain.
- Keep fragment cost proportional to screen coverage: transparent, full-screen, and particle shaders are overdraw-bound. Avoid loops with large trip counts and many texture reads on mobile.
- Use `render_mode` deliberately: `unshaded`, `blend_add`, `depth_draw_never`, `cull_disabled`, `shadows_disabled`, `fog_disabled`, `diffuse_toon`, `specular_toon`, `world_vertex_coords`.

## Fresnel rim (state readability, shields, hero separation)

```glsl
shader_type spatial;

uniform vec4 albedo : source_color = vec4(0.10, 0.12, 0.14, 1.0);
uniform vec4 rim_color : source_color = vec4(0.30, 0.90, 1.00, 1.0);
uniform float rim_power : hint_range(0.5, 8.0) = 3.0;
uniform float rim_energy : hint_range(0.0, 8.0) = 1.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	EMISSION = rim_color.rgb * fresnel * rim_energy;
}
```

Energy above 1.0 only reads as glow when `Environment.glow_enabled` and `glow_hdr_threshold` are set accordingly.

## Dissolve with glowing edge (spawn/despawn, death)

```glsl
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;   // NoiseTexture2D, seamless
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float edge_width : hint_range(0.0, 0.3) = 0.06;
uniform vec4 edge_color : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform float edge_energy : hint_range(0.0, 10.0) = 4.0;
instance uniform float dissolve_instance : hint_range(0.0, 1.0) = 0.0;  // per-instance without new materials

void fragment() {
	float amount = clamp(dissolve + dissolve_instance, 0.0, 1.0);
	float n = texture(noise_tex, UV * 2.0).r;
	if (n < amount) {
		discard;
	}
	float edge = 1.0 - smoothstep(0.0, edge_width, n - amount);
	ALBEDO = texture(albedo_tex, UV).rgb;
	EMISSION = edge_color.rgb * edge * edge_energy;
}
```

`set_instance_shader_parameter("dissolve_instance", v)` on a `GeometryInstance3D` animates one object while all share the material. (Instance uniforms are unavailable in Compatibility on some versions — fall back to per-object material duplicates there.)

## Triplanar world-space detail (UV-independent props, terrain)

For the common case use `StandardMaterial3D.uv1_triplanar = true` (and `uv1_world_triplanar` for world space). Custom version with blend sharpness:

```glsl
shader_type spatial;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile : hint_range(0.05, 4.0) = 0.5;
uniform float sharpness : hint_range(1.0, 16.0) = 6.0;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 w = pow(abs(world_normal), vec3(sharpness));
	w /= max(w.x + w.y + w.z, 1e-5);
	vec3 x = texture(tex, world_pos.zy * tile).rgb;
	vec3 y = texture(tex, world_pos.xz * tile).rgb;
	vec3 z = texture(tex, world_pos.xy * tile).rgb;
	ALBEDO = x * w.x + y * w.y + z * w.z;
}
```

## Stylized (toon) lighting

```glsl
shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec4 albedo : source_color = vec4(0.9, 0.55, 0.2, 1.0);
void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = 0.6;
}
```

Add an outline with a second material in `next_pass` (inverted hull: `render_mode cull_front, unshaded;` and `VERTEX += NORMAL * outline_width;` in `vertex()`).

## Wind sway (foliage, flags, cloth cards)

```glsl
shader_type spatial;
render_mode cull_disabled;

global uniform float fx_time;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.15;
uniform float speed = 1.6;

void vertex() {
	float mask = clamp(VERTEX.y, 0.0, 1.0);          // base stays planted
	float phase = fx_time * speed + VERTEX.x * 0.7 + VERTEX.z * 0.5;
	VERTEX.x += sin(phase) * strength * mask;
	VERTEX.z += cos(phase * 0.8) * strength * 0.5 * mask;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
```

Set `custom_aabb`/`extra_cull_margin` on the mesh so displaced geometry is not culled early.

## Procedural sky

```glsl
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.05, 0.10, 0.25);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.55, 0.30);
uniform vec3 ground_color : source_color = vec3(0.04, 0.05, 0.06);
uniform float horizon_sharpness : hint_range(0.2, 4.0) = 0.8;

void sky() {
	float h = EYEDIR.y;
	vec3 sky_col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), horizon_sharpness));
	COLOR = h >= 0.0 ? sky_col : mix(horizon_color, ground_color, clamp(-h * 3.0, 0.0, 1.0));
}
```

Assign through `Sky.sky_material = ShaderMaterial` and `Environment.background_mode = BG_SKY`; `ProceduralSkyMaterial`/`PhysicalSkyMaterial`/a generated panorama (`godot-image-generator`) are cheaper to author and often enough.

## Blob contact shadow (cheap grounding for pickups and hovering props)

```glsl
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.55;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - smoothstep(0.15, 1.0, d)) * strength;
}
```

Put it on a `QuadMesh` (or `PlaneMesh`) laid flat 2 cm above the ground, or use a `Decal` node with a radial `GradientTexture2D` projected downward.

## Screen-space finishing (vignette, grain, aberration)

A full-screen `ColorRect` under a `CanvasLayer` samples everything rendered beneath it (3D scene and lower canvas layers) and is cheap to author and toggle:

```glsl
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float vignette : hint_range(0.0, 1.0) = 0.25;
uniform float aberration : hint_range(0.0, 0.01) = 0.0;   // keep 0 except on brief impacts

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - vec2(0.5);
	float r = texture(screen_tex, uv + dir * aberration).r;
	float g = texture(screen_tex, uv).g;
	float b = texture(screen_tex, uv - dir * aberration).b;
	float v = 1.0 - vignette * smoothstep(0.35, 0.95, length(dir) * 1.41);
	COLOR = vec4(vec3(r, g, b) * v, 1.0);
}
```

Set the `ColorRect` `mouse_filter` to Ignore and anchor it full-rect. This post sees the 3D result after tonemapping, so it cannot do HDR work; for depth-aware or HDR-aware post use a `CompositorEffect` (Forward+, Godot 4.3+) or a full-screen quad spatial shader (`POSITION = vec4(VERTEX.xy, 1.0, 1.0);` in `vertex()` with a 2x2 `QuadMesh`, `flip_faces`, and a large `extra_cull_margin`; the clip-space depth constant differs between Godot versions — follow the "Advanced post-processing" docs for the installed one). `godot-aaa-vfx-builder` ships an optical impact pass built on the canvas approach.

## Environment settings that earn their cost

| Setting | Guidance |
| --- | --- |
| `tonemap_mode` | Filmic/ACES for cinematic stylized, AgX (4.4+) for neutral saturated highlights, Linear for flat-color arcade; compare on active-play frames |
| `glow_enabled` | `glow_hdr_threshold` 1.0–1.3 so only emissive/HDR pixels glow, modest `glow_intensity`/`glow_strength` (0.4–0.8), few levels on mobile; blend mode Screen/Softlight per taste |
| `ssao_enabled` (Forward+) | radius 1–2 m, intensity 1–2; contact depth for hero scenes; off on Mobile/Compatibility |
| `ssil_enabled`, `sdfgi_enabled` (Forward+) | showpiece GI; expensive; set `sdfgi_cascades` and distance to the play space |
| `fog_enabled` | tint matches the sky horizon; density just enough to separate depth layers |
| `adjustment_*` | final contrast/saturation/brightness (or a 1D LUT) instead of per-material hacks |
| `CameraAttributesPractical` | `dof_blur_*` only for menus/cinematics; `auto_exposure_enabled` off for readable gameplay |

## Checklist before claiming "premium shaders"

Compiles on every renderer the project ships · no per-frame resource allocation from scripts · no shared-material mutation for per-object state · deterministic under the paused/reduced-motion hooks (no raw `TIME`) · transparent/overdraw cost measured during peak play · mobile fallback or explicit exclusion · looks right at gameplay camera distance, not just in the material preview.
