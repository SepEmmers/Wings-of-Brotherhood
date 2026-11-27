shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool has_albedo_tex = false;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_vertex_color = false;
uniform bool vertex_color_is_srgb = false;
uniform bool use_triplanar = false;
uniform vec3 uv1_scale = vec3(1.0, 1.0, 1.0);

uniform int cel_mode = 1; // 1 = Storybook 3-band, 2 = Woodcut 4-band, 3 = Painterly Sunlit 2-band
uniform float roughness_val = 0.85;
uniform float metallic_val = 0.05;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

varying vec3 v_tri_pos;
varying vec3 v_tri_norm;

vec4 sample_triplanar(vec3 p, vec3 n) {
	vec3 w = pow(max(abs(n), vec3(0.0001)), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec4 tx = texture(albedo_tex, p.zy * uv1_scale.zy);
	vec4 ty = texture(albedo_tex, p.xz * uv1_scale.xz);
	vec4 tz = texture(albedo_tex, p.xy * uv1_scale.xy);
	return tx * w.x + ty * w.y + tz * w.z;
}

void vertex() {
	v_tri_pos = VERTEX;
	v_tri_norm = NORMAL;
}

void fragment() {
	vec3 base_col = albedo_tint.rgb;
	if (has_albedo_tex) {
		vec4 tex_col = use_triplanar
			? sample_triplanar(v_tri_pos, v_tri_norm)
			: texture(albedo_tex, UV * uv1_scale.xy);
		base_col *= tex_col.rgb;
	}
	if (use_vertex_color) {
		vec3 vc = vertex_color_is_srgb ? pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) : COLOR.rgb;
		base_col *= vc;
	}
	ALBEDO = base_col;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	EMISSION = emission_color * emission_energy;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float atten = clamp(ATTENUATION, 0.0, 1.0);
	float lit = clamp(ndotl, 0.0, 1.0) * atten;
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);

	float band = 0.0;
	vec3 shadow_tint = vec3(0.24, 0.26, 0.36);
	vec3 highlight_tint = vec3(1.04, 1.01, 0.96);
	float rim_amt = 0.22;
	float shadow_floor = 0.10;

	if (cel_mode == 2) {
		// Woodcut Ink: crisp 4-band engraving ramp + deep charcoal-slate shadow
		band = smoothstep(0.05, 0.08, lit) * 0.34
			+ smoothstep(0.32, 0.36, lit) * 0.30
			+ smoothstep(0.62, 0.66, lit) * 0.24
			+ smoothstep(0.84, 0.88, lit) * 0.16;
		shadow_tint = vec3(0.16, 0.15, 0.22);
		highlight_tint = vec3(1.08, 1.03, 0.92);
		rim_amt = 0.30;
		shadow_floor = 0.08;
	} else if (cel_mode == 3) {
		// Painterly Sunlit: lush 2-band warm sun / cool periwinkle shadow
		band = smoothstep(0.10, 0.24, lit) * 0.72
			+ smoothstep(0.64, 0.78, lit) * 0.32;
		shadow_tint = vec3(0.30, 0.28, 0.44);
		highlight_tint = vec3(1.08, 1.02, 0.90);
		rim_amt = 0.20;
		shadow_floor = 0.15;
	} else {
		// Storybook Cel: balanced 3-band toon shading with warm highlights
		band = smoothstep(0.06, 0.12, lit) * 0.42
			+ smoothstep(0.42, 0.48, lit) * 0.38
			+ smoothstep(0.76, 0.82, lit) * 0.24;
		shadow_tint = vec3(0.24, 0.26, 0.38);
		highlight_tint = vec3(1.05, 1.01, 0.95);
		rim_amt = 0.24;
		shadow_floor = 0.10;
	}

	vec3 toon_col = mix(shadow_tint * shadow_floor, highlight_tint, clamp(band, 0.0, 1.08));
	DIFFUSE_LIGHT += toon_col * LIGHT_COLOR / 3.14159265;

	// Stepped stylized specular highlight + Fresnel rim highlight
	vec3 half_v = normalize(LIGHT + VIEW);
	float ndoth = max(dot(NORMAL, half_v), 0.0);
	float spec_thresh = mix(0.95, 0.72, clamp(1.0 - roughness_val, 0.0, 1.0));
	float spec_band = smoothstep(spec_thresh - 0.03, spec_thresh + 0.02, ndoth) * (1.0 - roughness_val * 0.75) * atten;
	float rim = pow(1.0 - ndotv, 3.0) * smoothstep(0.12, 0.45, lit) * rim_amt;
	SPECULAR_LIGHT += (vec3(spec_band * 0.45) + highlight_tint * rim * 0.42) * LIGHT_COLOR / 3.14159265;
}
