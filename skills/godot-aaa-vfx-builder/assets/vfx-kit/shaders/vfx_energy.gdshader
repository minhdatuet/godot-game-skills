// Additive energy shell / beam / sigil surface.
// Layers: fresnel body + two-phase flowmap-advected noise + color-ramp erosion
// + depth-softened intersections with a luminous contact rim.
// Drive `effect_time`, `erosion`, and `intensity` from script (VfxTimeline) --
// never from the built-in TIME -- so pause, hitstop, and baselines stay
// deterministic. `intensity` above 1.0 is HDR and feeds Environment glow.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D flow_tex : filter_linear_mipmap, repeat_enable;       // NoiseTexture2D with as_normal_map = true
uniform sampler2D ramp_tex : source_color, filter_linear, repeat_disable; // x: dark rim -> mid body -> hot core

uniform bool use_depth = true;        // false on low-end tiers: no soft intersections
uniform bool compat_depth = false;    // Compatibility renderer stores depth as [0,1] -> remap to NDC [-1,1]
uniform float depth_fade_distance : hint_range(0.01, 4.0) = 0.6;
uniform float contact_rim : hint_range(0.0, 8.0) = 2.0;

uniform float effect_time = 0.0;      // seconds of EFFECT time
uniform float scroll_speed = 0.6;
uniform float flow_strength : hint_range(0.0, 0.5) = 0.12;
uniform float noise_scale : hint_range(0.2, 8.0) = 1.5;

uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
uniform float body_alpha : hint_range(0.0, 1.0) = 0.35;
uniform float erosion : hint_range(0.0, 1.0) = 0.0;
uniform float edge_width : hint_range(0.01, 0.4) = 0.10;
uniform float intensity : hint_range(0.0, 8.0) = 1.0;   // HDR gain from the timeline
uniform float flicker : hint_range(0.0, 1.0) = 0.15;

float soft_depth(vec2 screen_uv, vec3 frag_view_pos, mat4 inv_proj) {
	if (!use_depth) {
		return 1.0;
	}
	float d = textureLod(depth_texture, screen_uv, 0.0).r;
	float ndc_z = compat_depth ? d * 2.0 - 1.0 : d;
	vec4 p = inv_proj * vec4(screen_uv * 2.0 - 1.0, ndc_z, 1.0);
	float scene_dist = -(p.xyz / p.w).z;       // distance of the opaque surface in front of the camera
	float frag_dist = -frag_view_pos.z;        // distance of this fragment
	return clamp((scene_dist - frag_dist) / depth_fade_distance, 0.0, 1.0);
}

float flow_noise(vec2 uv) {
	vec2 flow = texture(flow_tex, uv).rg * 2.0 - 1.0;
	float t = effect_time * scroll_speed;
	float p0 = fract(t);
	float p1 = fract(t + 0.5);
	float n0 = texture(noise_tex, uv * noise_scale - flow * flow_strength * p0).r;
	float n1 = texture(noise_tex, uv * noise_scale - flow * flow_strength * p1 + vec2(0.37, 0.11)).r;
	return mix(n0, n1, 1.0 - abs(1.0 - 2.0 * p0));   // 2-phase blend hides the advection reset
}

void fragment() {
	vec3 n = normalize(NORMAL + vec3(1e-5));
	float fresnel = pow(max(1.0 - clamp(dot(n, normalize(VIEW + vec3(1e-5))), 0.0, 1.0), 1e-4), rim_power);

	float noise = flow_noise(UV);
	float shape = mix(body_alpha, 1.0, fresnel);
	float field = noise * shape;

	// Erosion: carve the shell away; the leading edge burns hot.
	float mask = smoothstep(erosion, erosion + edge_width, field + 0.0001);
	float edge = 1.0 - smoothstep(0.0, edge_width, field - erosion);

	float fade = soft_depth(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
	float contact = (1.0 - fade) * contact_rim;     // bright seam where the shell meets the floor/walls

	float heat = clamp(fresnel * 0.6 + edge * 0.8 + noise * 0.3, 0.0, 1.0);
	vec3 col = texture(ramp_tex, vec2(heat, 0.5)).rgb;
	vec3 hot = texture(ramp_tex, vec2(1.0, 0.5)).rgb;

	float pulse = 1.0 - flicker * (0.5 + 0.5 * sin(effect_time * 37.0));
	vec3 energy = (col * mask * fade + hot * contact * mask) * intensity * pulse;

	ALBEDO = max(energy, vec3(0.0));
	ALPHA = clamp(max(mask * fade, contact * mask), 0.0, 1.0);
}
