shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// High-Depth Parallax-Occluded Flemish Cobblestone Plaza Shader v4.
// 4-step Parallax Occlusion Mapping (POM) gives every cobblestone genuine 3D beveled relief,
// deep recessed dusty mortar, golden grazing stone-edge specular rims, and rich cool cast shadows!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D height_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_height_tex = false;

uniform float tile_scale = 0.40;
uniform float parallax_depth : hint_range(0.0, 0.08) = 0.026;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.35;
uniform vec3 cobble_tint : source_color = vec3(1.00, 0.96, 0.91);
uniform vec3 shadow_tint : source_color = vec3(0.34, 0.37, 0.54);
uniform float sheen_strength : hint_range(0.0, 0.5) = 0.24;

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
	// Subtle world-space UV distortion breaks any ruler-straight tile grid!
	vec2 warp = vec2(
		_vn(v_world_pos.xz * 0.20) - 0.5,
		_vn(v_world_pos.xz * 0.20 + vec2(7.3, 3.1)) - 0.5
	) * 0.045;
	vec2 uv = v_world_pos.xz * tile_scale + warp;

	// Fast 4-step Parallax Occlusion Mapping (gives true 3D beveled stone height!)
	if (use_height_tex && parallax_depth > 0.0005) {
		vec3 view_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
		vec2 p_dir = (view_w.xz / max(abs(view_w.y), 0.35)) * parallax_depth;
		vec2 cur_uv = uv;
		float layer_d = 0.25;
		float cur_d = 0.0;
		float h = texture(height_tex, cur_uv).r;
		for (int i = 0; i < 4; i++) {
			if (cur_d < (1.0 - h)) {
				cur_uv -= p_dir * layer_d;
				h = texture(height_tex, cur_uv).r;
				cur_d += layer_d;
			}
		}
		uv = cur_uv;
	}

	vec3 alb = texture(albedo_tex, uv).rgb * cobble_tint;
	float rgh = texture(rough_tex, uv).r;
	float hgt = use_height_tex ? texture(height_tex, uv).r : 0.65;

	// Multi-scale weathered sand/dust & worn foot-traffic washes across the square
	float m1 = _vn(v_world_pos.xz * 0.10);
	float m2 = _vn(v_world_pos.xz * 0.28 + vec2(5.2, 1.9));
	float dust = smoothstep(0.42, 0.86, _vn(v_world_pos.xz * 0.18 + vec2(11.4, 2.7)));
	float macro = m1 * 0.58 + m2 * 0.42;
	vec3 warm_wash = vec3(1.08, 1.02, 0.94);
	vec3 cool_wash = vec3(0.84, 0.85, 0.92);
	alb *= mix(cool_wash, warm_wash, macro);
	alb = mix(alb, vec3(0.50, 0.45, 0.39), dust * 0.16);

	// Recessed dark mortar crevice AO so every stone reads crisp & grounded!
	float mortar_ao = mix(0.66, 1.06, smoothstep(0.08, 0.72, hgt));
	alb *= mortar_ao;

	// Grounded ambient occlusion along right guildhouse & midground stall bases
	float wall_ao = smoothstep(4.2, 6.8, v_world_pos.x) * 0.24;
	alb *= (1.0 - wall_ao);

	ALBEDO = clamp(alb, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(0.46, 0.96, rgh), 0.44, 0.98);
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + 0.08) / 1.08, 0.0, 1.0);
	float lit = wrapped * ATTENUATION;

	// Bold, rich cool-slate cast shadows contrasting cleanly against warm golden sunlit cobbles!
	vec3 shade_col = mix(shadow_tint, vec3(1.0), lit);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * shade_col * mix(0.10, 1.0, lit) * 0.76;

	// Warm golden-hour grazing specular catchlight along beveled cobble stone tops!
	vec3 half_v = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_v), 0.0);
	float stone_mask = clamp((0.82 - ROUGHNESS) * 2.8, 0.0, 1.0);
	float spec = pow(ndh, 28.0) * sheen_strength * stone_mask;
	SPECULAR_LIGHT += LIGHT_COLOR * spec * max(ndl, 0.0) * ATTENUATION;
}
