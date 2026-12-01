# VFX Shaders and Textures (Godot 4)

Shared procedural textures, depth-softened shaders, flow advection, erosion, SDF sigils, and the impact post pass. Shader snippets follow the documented Godot 4 shading language; compile them in a rendering run before relying on them (headless runs never compile shaders). The kit in `assets/vfx-kit/` implements everything below.

## Shared textures — create once

Four shared textures cover most effects, each `<= 384 px` on desktop and `<= 256 px` on mobile:

| Texture | Source | Used for |
| --- | --- | --- |
| `noise` | `NoiseTexture2D` + `FastNoiseLite` (simplex-smooth, 4 octaves, `seamless = true`) | erosion fields, smoke density, energy turbulence |
| `flow` | same noise with `as_normal_map = true` (vector field in `.rg`) | two-phase flow advection |
| `puff` | `GradientTexture2D` radial (alpha = soft disc) | smoke/dust billboards |
| `glint` | procedural four-point star `Image` | sparks, pickups, lens flare cards |

`NoiseTexture2D` generates asynchronously: its `get_image()` is `null` for a few frames. In capture paths `await ProceduralVfxTextures.ready_texture(tex)` (or just wait several frames) before reading pixels, or the first baseline shows un-noised shapes.

Color ramps are 1D `GradientTexture1D` textures with `use_hdr = true` (Godot 4.2+) so the hot end can exceed 1.0: **dark rim → mid body → hot HDR core**. Three values per effect keeps a palette disciplined; the shader samples the ramp by "heat" (fresnel, erosion edge, noise).

## Depth softening

```glsl
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool use_depth = true;
uniform bool compat_depth = false;           // Compatibility renderer: depth in [0,1], remap to NDC
uniform float depth_fade_distance = 0.6;

float soft_depth(vec2 screen_uv, vec3 frag_view_pos, mat4 inv_proj) {
	if (!use_depth) { return 1.0; }
	float d = textureLod(depth_texture, screen_uv, 0.0).r;
	float ndc_z = compat_depth ? d * 2.0 - 1.0 : d;
	vec4 p = inv_proj * vec4(screen_uv * 2.0 - 1.0, ndc_z, 1.0);
	float scene_dist = -(p.xyz / p.w).z;     // opaque surface distance along view
	float frag_dist = -frag_view_pos.z;      // this fragment's distance
	return clamp((scene_dist - frag_dist) / depth_fade_distance, 0.0, 1.0);
}
// in fragment(): float fade = soft_depth(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
```

Use `fade` to multiply alpha/color (soft intersections) and `1.0 - fade` for a **contact rim** (a bright seam where a shield dome meets the floor). Render modes for soft VFX: `unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled` plus `blend_add` (energy) or `blend_mix` (smoke). Transparent objects are depth-sorted per object, not per fragment: split large overlapping layers into separate meshes with `sorting_offset`, and draw additive layers last.

## Two-phase flow advection

Warping a texture by a flow vector eventually looks stretched; blending two phases offset by half a cycle hides the reset:

```glsl
float flow_noise(vec2 uv) {
	vec2 flow = texture(flow_tex, uv).rg * 2.0 - 1.0;
	float t = effect_time * scroll_speed;
	float p0 = fract(t);
	float p1 = fract(t + 0.5);
	float n0 = texture(noise_tex, uv * noise_scale - flow * flow_strength * p0).r;
	float n1 = texture(noise_tex, uv * noise_scale - flow * flow_strength * p1 + vec2(0.37, 0.11)).r;
	return mix(n0, n1, 1.0 - abs(1.0 - 2.0 * p0));   // weight of phase 1 peaks when phase 0 is most distorted
}
```

`effect_time` is a script-driven uniform (seconds of effect age). Never use `TIME` for paused or baselined effects.

## Color-ramp erosion

```glsl
float field = noise * shape;                                 // shape: fresnel-weighted body
float mask = smoothstep(erosion, erosion + edge_width, field);
float edge = 1.0 - smoothstep(0.0, edge_width, field - erosion);
vec3 col = texture(ramp_tex, vec2(clamp(fresnel * 0.6 + edge * 0.8 + noise * 0.3, 0.0, 1.0), 0.5)).rgb;
```

Drive `erosion` from `VfxTimeline.erosion_at(t)` (0 at the climax, 1 at the end): the effect eats away along the noise field with a glowing leading edge, then leaves soot. Drive `intensity` from `VfxTimeline.intensity_at(t)` for the HDR gain.

## SDF sigils and reticles (anticipation, telegraph)

Procedural vector shapes stay crisp at any distance and cost no texture memory. Use them on a `QuadMesh` facing the camera or lying on the ground:

```glsl
float sd_ring(vec2 p, float r, float w)  { return abs(length(p) - r) - w; }
float sd_box(vec2 p, vec2 b)             { vec2 d = abs(p) - b; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
float sd_triangle_ticks(vec2 p, float n) { float a = atan(p.y, p.x); return abs(fract(a * n / 6.2831853) - 0.5) - 0.12; }

// in fragment(): vec2 p = UV * 2.0 - 1.0;
float ring = 1.0 - smoothstep(0.0, 0.02, sd_ring(p, 0.8 - 0.3 * suction, 0.025));
float ticks = (1.0 - smoothstep(0.0, 0.03, sd_triangle_ticks(p, 12.0))) * step(0.62, length(p)) * step(length(p), 0.78);
float alpha = clamp(ring + ticks, 0.0, 1.0);
```

Animate `suction` (0..1) from the anticipation phase so the sigil collapses inward. Keep telegraph alpha low inside and bright on the edge so it reads without hiding the floor.

## Optical impact post (`ImpactPost`)

`shaders/impact_post.gdshader` + `impact_post.gd`: a hidden `ColorRect` on a `CanvasLayer` samples `hint_screen_texture`.

- **Shockwave**: a ring of radius `shock_radius` and width `shock_width` displaces UVs along the radial direction by `shock_strength`; a small chromatic split rides on the ring. `trigger_shockwave(world_pos, camera, strength, duration)` converts the world point with `Camera3D.unproject_position`.
- **Impact frame**: 1–3 frames of `step(threshold, luma)` posterized contrast at the climax. Strobing — gated by reduced motion.
- **Wash**: a short color flash blended over the frame.
- Call `tick(real_delta)` every frame with the unscaled delta so it plays through hitstop. The rect is `visible = false` while nothing is active.

Low-end tiers skip the pass and flash a `ColorRect` instead. A depth-aware variant (heat-haze masks, true lensing before tonemapping) needs a `CompositorEffect`.

## NaN and precision guards

`pow(max(x, 1e-4), p)` · `normalize(v + vec3(1e-5))` · `x / max(y, 1e-4)` · clamp `acos`/`asin` arguments · avoid `sqrt` of negatives · prefer `x * x` for squares. Use `highp` for time-like uniforms on mobile when sin/fract patterns shimmer after long runs: wrap effect time in script (`fmod(t, 1000.0)`) rather than letting it grow.
