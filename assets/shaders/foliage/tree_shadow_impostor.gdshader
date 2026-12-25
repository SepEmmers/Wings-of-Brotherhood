shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// Flight-Safe 6-Triangle Tree Shadow Proxy Shader (Godot 4.3 Forward+)
// Attached to SHADOW_CASTING_SETTING_SHADOWS_ONLY MultiMeshInstance3D chunks using a
// Cross-Card (X-shape vertical cards, 4 tris) + Horizontal Crown Cap (2 tris) = 6 tris/tree.
// Prevents shadows from thinning into razor lines at high altitude or near-noon sun angles,
// while costing a tiny fraction of full 3D canopy shadow rasterization.

uniform sampler2D tex_silhouette : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_top_crown : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor_threshold : hint_range(0.05, 0.95) = 0.42;
uniform vec2 wind_direction = vec2(0.84, 0.54);
uniform float wind_speed = 1.25;
uniform float sway_amp = 0.14;

varying float v_is_cap;

void vertex() {
	v_is_cap = UV2.x;
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	// Synchronized subtle wind sway so ground shadows breathe organically with 3D canopies
	float h_w = mix(clamp(1.0 - UV.y, 0.0, 1.0), 0.85, v_is_cap);
	vec2 w_dir = normalize(wind_direction + vec2(0.0001));
	float gust = sin(TIME * wind_speed + world_origin.x * 0.11 + world_origin.z * 0.09);
	vec3 sway_ws = vec3(w_dir.x, 0.0, w_dir.y) * gust * sway_amp * h_w;

	mat3 inv_basis = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv_basis * sway_ws;
}

void fragment() {
	vec4 tex = (v_is_cap > 0.5) ? texture(tex_top_crown, UV) : texture(tex_silhouette, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	ALBEDO = vec3(0.0);
}
