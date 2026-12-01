// Optical impact pass: radial shockwave refraction with chromatic split,
// 1-3 frame high-contrast impact frame, and a color wash. Applied through a
// full-screen ColorRect on a CanvasLayer (see impact_post.gd) so it samples the
// finished 3D frame. The ColorRect is hidden while idle (zero cost).
// Strobing parts (impact_frame, aberration) are skipped in reduced-motion mode
// by the controller.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform vec2 shock_center = vec2(0.5, 0.5);                  // screen UV
uniform float shock_radius : hint_range(0.0, 2.0) = 0.0;     // in aspect-corrected UV units
uniform float shock_width : hint_range(0.005, 0.5) = 0.08;
uniform float shock_strength : hint_range(0.0, 0.2) = 0.0;
uniform float aberration : hint_range(0.0, 0.06) = 0.0;
uniform float aspect = 1.7778;

uniform float impact_frame : hint_range(0.0, 1.0) = 0.0;
uniform float impact_threshold : hint_range(0.0, 1.0) = 0.5;
uniform vec4 wash_color : source_color = vec4(1.0, 0.92, 0.75, 1.0);
uniform float wash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 delta = (uv - shock_center) * vec2(aspect, 1.0);
	float dist = length(delta);
	vec2 dir = delta / max(dist, 1e-4);

	float ring = smoothstep(shock_radius - shock_width, shock_radius, dist)
		* (1.0 - smoothstep(shock_radius, shock_radius + shock_width, dist));
	vec2 offset = dir * ring * shock_strength * vec2(1.0 / aspect, 1.0);

	vec3 col;
	col.r = texture(screen_tex, uv - offset * (1.0 + aberration * 8.0)).r;
	col.g = texture(screen_tex, uv - offset).g;
	col.b = texture(screen_tex, uv - offset * (1.0 - aberration * 8.0)).b;

	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(step(impact_threshold, luma)), impact_frame);
	col = mix(col, wash_color.rgb, wash_amount);
	COLOR = vec4(col, 1.0);
}
