shader_type spatial;
render_mode specular_schlick_ggx, cull_back, depth_draw_never;

// Multi-scale organic alpha-feathered ground patch (cobble aprons fusing smoothly into earth/grass).

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float uv_density = 0.58;
uniform float feather_uv = 0.34;
uniform float pixel_grid = 16.0;
uniform float normal_scale = 1.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec3 col = texture(albedo_tex, wp * uv_density).rgb * tint.rgb;
	vec3 n_ts = texture(normal_tex, wp * uv_density).xyz * 2.0 - 1.0;

	vec2 uv_warp = vec2(
		vnoise(wp * 0.65 + vec2(3.1, 8.7)) * 2.0 - 1.0,
		vnoise(wp * 0.65 + vec2(14.3, 2.9)) * 2.0 - 1.0
	) * 0.10;
	vec2 centered = abs(UV - vec2(0.5) + uv_warp) * 2.0;
	float box_d = max(centered.x, centered.y);
	float rad_d = length(centered);
	float edge_d = mix(box_d, rad_d, 0.45);

	float med_patch = (vnoise(wp * 1.4 + vec2(5.2, 11.4)) * 0.65 + vnoise(wp * 2.8 + vec2(19.1, 4.3)) * 0.35) * 2.0 - 1.0;
	vec2 q_wp = floor(wp * pixel_grid) / pixel_grid;
	float n_pix = hash21(q_wp * 1.73) * 2.0 - 1.0;
	float org_n = med_patch * 0.65 + n_pix * 0.35;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));

	float mask = 1.0 - smoothstep(max(0.08, 1.0 - feather_uv * 1.45), 1.06, edge_d + org_n * 0.24 - (luma - 0.45) * 0.22);

	ALPHA = clamp(mask, 0.0, 1.0);
	ALBEDO = col;
	ROUGHNESS = 0.88;
	METALLIC = 0.04;

	n_ts.xy *= normal_scale;
	n_ts = normalize(vec3(n_ts.x, n_ts.y, max(0.08, n_ts.z)));
	vec3 w_norm = normalize(vec3(n_ts.x, n_ts.z, -n_ts.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
}
