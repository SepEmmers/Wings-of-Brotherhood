shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Stylized Painterly Bruges Cobblestone Ground Shader v2.
// Warm harmonious Flemish cobbles with deep dramatic cool-violet cast shadows & subtle low-sun satin sheen.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float tile_scale = 0.56;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.05;
uniform vec3 cobble_tint : source_color = vec3(0.96, 0.90, 0.84);
uniform vec3 shadow_tint : source_color = vec3(0.35, 0.37, 0.56);
uniform float sheen_strength : hint_range(0.0, 0.6) = 0.22;

varying vec3 v_world_pos;

float _h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.12);
	return fract(p.x * p.y);
}

float _vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(_h21(i), _h21(i + vec2(1.0, 0.0)), f.x),
		mix(_h21(i + vec2(0.0, 1.0)), _h21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = v_world_pos.xz * tile_scale;
	vec3 alb = texture(albedo_tex, uv).rgb * cobble_tint;
	float rgh = texture(rough_tex, uv).r;

	// Macro warm golden sunlit / cool dusty plaza variation
	float m1 = _vn(v_world_pos.xz * 0.13);
	float m2 = _vn(v_world_pos.xz * 0.34 + vec2(5.2, 1.9));
	float macro = m1 * 0.65 + m2 * 0.35;
	vec3 warm_wash = vec3(1.07, 1.01, 0.93);
	vec3 cool_wash = vec3(0.88, 0.88, 0.94);
	alb *= mix(cool_wash, warm_wash, macro);

	// Subtle contact darkening near right guildhouse base
	float wall_ao = smoothstep(3.8, 6.6, v_world_pos.x) * 0.18;
	alb *= (1.0 - wall_ao);

	ALBEDO = clamp(alb, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(0.48, 0.95, rgh), 0.42, 0.98);
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + 0.10) / 1.10, 0.0, 1.0);
	float lit = wrapped * ATTENUATION;

	// Crisp dramatic golden sunlit cobbles vs cool-lavender cast shadows!
	vec3 shade_col = mix(shadow_tint, vec3(1.0), lit);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * shade_col * mix(0.06, 1.0, lit) * 0.76;

	vec3 half_v = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_v), 0.0);
	float stone_mask = clamp(1.0 - (ROUGHNESS - 0.44) * 2.0, 0.0, 1.0);
	float spec = pow(ndh, 28.0) * sheen_strength * stone_mask;
	SPECULAR_LIGHT += LIGHT_COLOR * spec * max(ndl, 0.0) * ATTENUATION;
}
