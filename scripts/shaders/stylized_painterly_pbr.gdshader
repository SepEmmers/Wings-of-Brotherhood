shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Unified Soft Stylized-PBR Shader v2 (Sea of Thieves / Fable / Overwatch painterly style).
// Velvety matte cloth/plaster (zero plastic glare!), crisp specular on brass/leather/eyes,
// warm sunlit key wrapping smoothly into cool lavender-indigo shadows, subtle golden rim.

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool use_albedo_tex = false;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool use_normal_tex = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.75;

uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic;
uniform bool use_rough_tex = false;
uniform float roughness_val : hint_range(0.04, 1.0) = 0.80;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

uniform vec3 emission_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_strength : hint_range(0.0, 4.0) = 0.0;

uniform bool use_vertex_color = false;
uniform float saturation_boost : hint_range(0.5, 1.5) = 1.08;
uniform float wrap_diffuse : hint_range(0.0, 0.5) = 0.20;
uniform vec3 shadow_tint : source_color = vec3(0.38, 0.40, 0.58);
uniform float shadow_lift : hint_range(0.0, 0.6) = 0.08;

uniform vec3 rim_color : source_color = vec3(1.0, 0.86, 0.60);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.18;
uniform float rim_power : hint_range(1.5, 8.0) = 4.2;

uniform float world_macro_var : hint_range(0.0, 0.2) = 0.045;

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

	if (world_macro_var > 0.001) {
		float mn = _vnoise(v_world_pos.xz * 0.22 + v_world_pos.y * 0.16);
		float mn2 = _vnoise(v_world_pos.xz * 0.58 - vec2(v_world_pos.y * 0.30, 1.7));
		float m = (mn * 0.65 + mn2 * 0.35) * 2.0 - 1.0;
		base *= (1.0 + m * world_macro_var);
	}

	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(luma), base, saturation_boost);
	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));

	float r = roughness_val;
	if (use_rough_tex) {
		r = clamp(texture(rough_tex, UV).r * roughness_val, 0.05, 1.0);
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
	// Soft painterly wrapped diffuse with crisp shadow grounding
	float wrapped = clamp((ndl + wrap_diffuse) / (1.0 + wrap_diffuse), 0.0, 1.0);
	float soft_lit = mix(wrapped, smoothstep(0.04, 0.88, wrapped), 0.32);
	float lit = soft_lit * ATTENUATION;

	// Warm sunlight transitioning into cool atmospheric lavender-violet shadow tint.
	// Note: Godot's custom light() already integrates sky ambient separately, so keep diffuse
	// energy strong (~0.78 instead of 1/PI) so sunlit planes glow warmly against crisp cool shadows!
	vec3 shade_col = mix(shadow_tint, vec3(1.0), lit);
	float energy_term = mix(shadow_lift, 1.0, lit);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * shade_col * energy_term * (1.0 - METALLIC * 0.88) * 0.76;

	// Physically-disciplined stylized specular: velvety matte cloth has near-zero glare,
	// leather gets soft warm sheen, brass & eyes gleam crisply!
	vec3 half_v = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_v), 0.0);
	float smoothness = clamp(1.0 - ROUGHNESS, 0.0, 1.0);
	float shininess = mix(8.0, 120.0, smoothness * smoothness);
	float spec_amp = pow(smoothness, 2.3) * mix(0.48, 1.15, METALLIC);
	float spec_pow = pow(ndh, shininess) * spec_amp;
	vec3 spec_tint = mix(vec3(1.0), ALBEDO, METALLIC);
	SPECULAR_LIGHT += spec_tint * LIGHT_COLOR * spec_pow * max(ndl, 0.0) * ATTENUATION;

	// Subtle golden-hour Fresnel rim strictly on backlit/sidelit silhouettes
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float rim_mask = smoothstep(0.0, 0.65, ndl) * ATTENUATION;
	SPECULAR_LIGHT += rim_color * LIGHT_COLOR * fresnel * rim_mask * rim_strength * (0.28 + 0.72 * smoothness);
}
