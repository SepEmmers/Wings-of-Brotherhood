shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// Stylized Tree Canopy Shader (Godot 4.3 Forward+)
// - Tightly cut alpha-scissored leaf cards
// - Preserves transferred fluffy sphere/hemisphere normals evenly across front & back faces
// - Warm BACKLIGHT translucency through outer sunlit leaves
// - World-space FBM wind sway + optional high-frequency leaf flutter

uniform sampler2D tex_alb : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor_threshold : hint_range(0.05, 0.95) = 0.38;
// Coverage-preserving mipmap alpha boost prevents canopies thinning out during aerial flight
uniform float mip_alpha_boost : hint_range(0.0, 0.9) = 0.36;

group_uniforms shading;
uniform vec3 canopy_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float shade_bottom_mult : hint_range(0.4, 1.0) = 0.78;
uniform float shade_top_mult : hint_range(0.8, 1.3) = 1.08;
uniform float roughness_val : hint_range(0.2, 1.0) = 0.84;
uniform float specular_val : hint_range(0.0, 0.6) = 0.14;

group_uniforms translucency;
uniform float backlight_strength : hint_range(0.0, 2.0) = 0.42;
uniform vec3 backlight_tint : source_color = vec3(0.92, 1.0, 0.45);

group_uniforms wind;
uniform vec2 wind_direction = vec2(0.84, 0.54);
uniform float wind_speed = 1.25;
uniform float sway_amp = 0.14;
uniform bool enable_uv_flutter = true;
uniform float flutter_speed = 4.2;
uniform float flutter_amp = 0.045;

group_uniforms distance_fade;
uniform float fade_start = 420.0;
uniform float fade_end = 520.0;

varying vec3 v_col;
varying vec3 v_world_normal;
varying float v_outer_weight;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.13 + vec2(7.1, 11.4)) * 0.35;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wp_base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;

	float dist = distance(cam_pos, wp_base);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, dist);
	VERTEX *= dist_scale;

	float h_w = clamp((VERTEX.y - 0.85) * 0.24, 0.0, 1.0);
	vec2 w_dir = normalize(wind_direction + vec2(0.0001));
	float gust = fbm2(wp.xz * 0.045 - w_dir * (TIME * wind_speed)) * 2.0 - 0.75;
	vec2 world_sway = w_dir * gust * sway_amp * h_w;

	if (enable_uv_flutter) {
		float edge_w = length(UV - vec2(0.5)) * 1.414;
		float flutter = sin(TIME * flutter_speed + wp.x * 1.45 + wp.z * 1.25 + wp.y * 0.9);
		world_sway += vec2(-w_dir.y, w_dir.x) * flutter * flutter_amp * edge_w * h_w;
		VERTEX.y += cos(TIME * flutter_speed * 0.8 + wp.x * 1.1) * flutter_amp * 0.35 * h_w;
	}

	mat3 inv_basis = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv_basis * vec3(world_sway.x, 0.0, world_sway.y);

	// Preserve transferred fluffy sphere/hemisphere normal in world space
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR.rgb;
	// Outer canopy cards have brighter vertex AO colors and catch more backlit translucency
	v_outer_weight = clamp((COLOR.r + COLOR.g + COLOR.b) / 3.0, 0.0, 1.0);
}

void fragment() {
	vec4 tex = texture(tex_alb, UV);
	// Coverage-preserving mipmap boost: compensates for mipmap alpha averaging at high altitude
	vec2 tex_sz = vec2(textureSize(tex_alb, 0));
	vec2 dx_v = dFdx(UV * tex_sz);
	vec2 dy_v = dFdy(UV * tex_sz);
	float mip_est = max(0.0, 0.5 * log2(max(dot(dx_v, dx_v), dot(dy_v, dy_v)) + 0.0001));
	float cov_alpha = clamp(tex.a * (1.0 + mip_est * mip_alpha_boost), 0.0, 1.0);
	ALPHA = cov_alpha;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;

	// Write transferred canopy normal directly in view space so double-sided leaf cards
	// never invert/darken on backfaces (fluffy stylized volume look).
	NORMAL = normalize((VIEW_MATRIX * vec4(v_world_normal, 0.0)).xyz);

	float up_fac = clamp(v_world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 lin_vcol = OUTPUT_IS_SRGB ? v_col : pow(max(v_col, vec3(0.0)), vec3(2.2));
	vec3 col = tex.rgb * lin_vcol * canopy_tint;
	col *= mix(shade_bottom_mult, shade_top_mult, up_fac);

	ALBEDO = col;
	ROUGHNESS = roughness_val;
	SPECULAR = specular_val;
	METALLIC = 0.0;

	// Soft backlit translucency strongest on outer sunlit canopy clusters
	float trans_mask = smoothstep(0.32, 0.95, v_outer_weight);
	BACKLIGHT = col * backlight_tint * backlight_strength * trans_mask;
}
