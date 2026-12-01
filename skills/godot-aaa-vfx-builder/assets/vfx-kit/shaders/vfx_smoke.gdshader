// Depth-softened smoke/dust/steam puffs for QuadMesh particle draw passes
// (billboards in vertex()). Alpha-blended (not additive) so it can darken the scene. Soft depth
// removes the hard line where a puff intersects the floor or a character.
// Pair with a lit-looking ramp (dark soot -> warm ember) and drive `erosion`
// from the timeline for the cooling aftermath.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D puff_tex : source_color, filter_linear_mipmap, repeat_disable;  // radial puff, alpha = shape
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ramp_tex : source_color, filter_linear, repeat_disable;         // x: dark soot -> hot ember

uniform bool use_depth = true;
uniform bool compat_depth = false;
uniform float depth_fade_distance : hint_range(0.05, 4.0) = 0.8;
uniform float effect_time = 0.0;
uniform float erosion : hint_range(0.0, 1.0) = 0.0;
uniform float edge_width : hint_range(0.02, 0.5) = 0.15;
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
uniform float ember_glow : hint_range(0.0, 4.0) = 0.0;   // HDR >1 lets hot edges glow

void vertex() {
	// Camera-facing billboard that keeps the particle's position and scale.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

float soft_depth(vec2 screen_uv, vec3 frag_view_pos, mat4 inv_proj) {
	if (!use_depth) {
		return 1.0;
	}
	float d = textureLod(depth_texture, screen_uv, 0.0).r;
	float ndc_z = compat_depth ? d * 2.0 - 1.0 : d;
	vec4 p = inv_proj * vec4(screen_uv * 2.0 - 1.0, ndc_z, 1.0);
	return clamp((-(p.xyz / p.w).z - (-frag_view_pos.z)) / depth_fade_distance, 0.0, 1.0);
}

void fragment() {
	vec4 puff = texture(puff_tex, UV);
	float n = texture(noise_tex, UV * 1.7 + vec2(effect_time * 0.05, -effect_time * 0.08)).r;
	float field = puff.a * mix(0.55, 1.0, n);
	float mask = smoothstep(erosion, erosion + edge_width, field);
	float edge = 1.0 - smoothstep(0.0, edge_width, field - erosion);

	float fade = soft_depth(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
	vec3 col = texture(ramp_tex, vec2(clamp(edge, 0.0, 1.0), 0.5)).rgb;
	ALBEDO = col + col * edge * ember_glow;
	ALPHA = mask * fade * opacity * COLOR.a;   // COLOR carries per-particle alpha fade
}
