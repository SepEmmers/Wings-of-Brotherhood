shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Matte Hand-Painted Stylized PBR Shader v3 (Zero Plastic Sheen!).
// Key anti-plastic discipline:
//   - ZERO Fresnel rim glare on matte materials (wool, linen, plaster, stone, skin)!
//   - Warm red-orange subsurface terminator scatter on skin so faces never look like grey PVC!
//   - Physically grounded Oren-Nayar-inspired rough diffuse flattening on high-roughness cloth/stone.
//   - Crisp specular strictly reserved for glossy eyes, burnished brass, and worn leather highlights.

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool use_albedo_tex = false;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool use_normal_tex = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.95;

uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic;
uniform bool use_rough_tex = false;
uniform float roughness_val : hint_range(0.04, 1.0) = 0.88;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

uniform vec3 emission_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_strength : hint_range(0.0, 4.0) = 0.0;

uniform bool use_vertex_color = false;
uniform float saturation_boost : hint_range(0.5, 1.5) = 1.05;
uniform float wrap_diffuse : hint_range(0.0, 0.5) = 0.16;
uniform vec3 shadow_tint : source_color = vec3(0.42, 0.43, 0.58);
uniform float shadow_lift : hint_range(0.0, 0.6) = 0.08;

// Warm subsurface terminator scatter (used on skin & warm cloth so shadow edges feel alive, not plastic!)
uniform float sss_strength : hint_range(0.0, 0.6) = 0.0;
uniform vec3 sss_color : source_color = vec3(0.95, 0.42, 0.24);
// Subtle warm golden-hour silhouette rim catchlight strictly for foreground characters (velvety, never plastic!)
uniform float char_rim_strength : hint_range(0.0, 0.4) = 0.0;
uniform vec3 char_rim_color : source_color = vec3(1.0, 0.86, 0.64);

uniform float world_macro_var : hint_range(0.0, 0.2) = 0.055;

varying vec3 v_world_pos;

float _hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float _vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = _hash21(i);
	float b = _hash21(i + vec2(1.0, 0.0));
	float c = _hash21(i + vec2(0.0, 1.0));
	float d = _hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = albedo_tint.rgb;
	if (use_albedo_tex) {
		base *= texture(albedo_tex, UV).rgb;
	}
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}

	// Organic painterly tonal breakup (kills uniform flat CG fills!)
	if (world_macro_var > 0.001) {
		float mn = _vnoise(v_world_pos.xz * 0.25 + v_world_pos.y * 0.20);
		float mn2 = _vnoise(v_world_pos.xz * 0.72 - vec2(v_world_pos.y * 0.40, 1.7));
		float m = (mn * 0.62 + mn2 * 0.38) * 2.0 - 1.0;
		base *= (1.0 + m * world_macro_var);
	}

	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(luma), base, saturation_boost);
	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));

	float r = roughness_val;
	if (use_rough_tex) {
		r = clamp(mix(roughness_val * 0.72, min(1.0, roughness_val * 1.12), texture(rough_tex, UV).r), 0.06, 0.99);
	}
	ROUGHNESS = r;
	METALLIC = metallic_val;

	if (use_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}

	if (emission_strength > 0.001) {
		EMISSION = emission_col * emission_strength;
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float ndv = max(dot(NORMAL, VIEW), 0.0);

	// Oren-Nayar-inspired matte softening for rough wool, linen, stone & brick (kills plastic smoothness!)
	float rough_sq = ROUGHNESS * ROUGHNESS;
	float wrapped = clamp((ndl + wrap_diffuse) / (1.0 + wrap_diffuse), 0.0, 1.0);
	float matte_lift = mix(wrapped, pow(wrapped, 0.86), rough_sq * 0.45);
	float lit = matte_lift * ATTENUATION;

	// Warm sunlit key transitions into cool atmospheric lavender shadow
	vec3 shade_col = mix(shadow_tint, vec3(1.0), lit);
	float energy_term = mix(shadow_lift, 1.0, lit);
	vec3 diff = ALBEDO * LIGHT_COLOR * shade_col * energy_term * (1.0 - METALLIC * 0.88) * 0.74;

	// Warm subsurface blood-flow glow right along skin shadow terminators!
	if (sss_strength > 0.001) {
		float term_band = exp(-pow((ndl - 0.04) / 0.30, 2.0)) * (0.35 + 0.65 * ATTENUATION);
		diff += ALBEDO * sss_color * LIGHT_COLOR * term_band * sss_strength * 0.65;
	}
	DIFFUSE_LIGHT += diff;

	// STRICTLY disciplined specular: ZERO plastic shine when ROUGHNESS > 0.76!
	float gloss = clamp((0.80 - ROUGHNESS) / 0.75, 0.0, 1.0);
	if (gloss > 0.01 || METALLIC > 0.05) {
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, half_v), 0.0);
		float shininess = mix(14.0, 140.0, gloss * gloss);
		float spec_amp = pow(gloss, 2.0) * mix(0.42, 1.15, METALLIC);
		vec3 spec_tint = mix(vec3(1.0), ALBEDO, METALLIC);
		SPECULAR_LIGHT += spec_tint * LIGHT_COLOR * pow(ndh, shininess) * spec_amp * max(ndl, 0.0) * ATTENUATION;
	}

	// Ultra-subtle grazing bounce ONLY on smooth leather/metal (NEVER plastic rim on matte cloth/skin!)
	if (gloss > 0.15) {
		float fresnel = pow(1.0 - ndv, 4.5);
		SPECULAR_LIGHT += LIGHT_COLOR * fresnel * max(ndl, 0.0) * ATTENUATION * gloss * 0.14;
	}

	// Restrained warm golden-hour sun-edge rim on characters (hair/shoulder/face separation off cobbles!)
	if (char_rim_strength > 0.001) {
		float edge_rim = pow(1.0 - ndv, 3.6) * smoothstep(-0.15, 0.55, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += ALBEDO * char_rim_color * edge_rim * char_rim_strength;
	}
}
