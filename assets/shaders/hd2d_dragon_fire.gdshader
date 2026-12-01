shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 core_color : source_color = vec3(1.0, 0.94, 0.58);
uniform vec3 mid_color : source_color = vec3(0.98, 0.42, 0.06);
uniform vec3 edge_color : source_color = vec3(0.68, 0.09, 0.02);
uniform float scroll_speed : hint_range(0.5, 16.0) = 6.2;
uniform float intensity : hint_range(0.0, 4.0) = 1.15;
uniform float turbulence : hint_range(0.0, 1.5) = 0.58;
uniform float wave_amp : hint_range(0.0, 0.6) = 0.16;
uniform float phase_offset = 0.0;
uniform float radial_mode : hint_range(0.0, 1.0) = 0.0;
uniform float cone_mode : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_uv;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.54;
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p = p * 2.17 + vec2(3.7, 1.9);
		amp *= 0.48;
	}
	return v;
}

void vertex() {
	v_uv = UV;
	float t = mod(TIME, 3600.0) * scroll_speed + phase_offset;
	float along = clamp(1.0 - UV.y, 0.0, 1.0);
	float sway_x = sin(along * 8.5 - t * 1.55 + phase_offset) * wave_amp * along;
	float sway_z = cos(along * 7.2 - t * 1.35 + phase_offset * 1.7) * wave_amp * along;
	if (radial_mode < 0.5) {
		VERTEX.x += sway_x;
		VERTEX.z += sway_z;
	} else {
		VERTEX.y += abs(sin(VERTEX.x * 5.0 + VERTEX.z * 5.0 - t)) * wave_amp * 0.45;
	}
}

void fragment() {
	float t = mod(TIME, 3600.0) * scroll_speed + phase_offset;
	float shape = 0.0;
	float heat = 0.0;

	if (radial_mode > 0.5) {
		// Glowing molten ground scorch & licking fire ring
		vec2 c = UV * 2.0 - vec2(1.0);
		float r = length(c);
		float ang = atan(c.y, c.x);
		float n1 = fbm(vec2(ang * 3.0, r * 4.5 - t * 0.72));
		float n2 = fbm(c * 5.2 + vec2(t * 0.42, -t * 0.55));
		float flames = mix(n1, n2, 0.52);
		float edge_r = 0.46 + flames * 0.50;
		shape = smoothstep(edge_r, edge_r - 0.30, r) * smoothstep(0.18, 0.62, flames + (1.0 - r) * 0.55);
		heat = clamp((1.0 - r * 1.15) * 0.78 + flames * 0.48, 0.0, 1.0);
	} else if (cone_mode > 0.5) {
		// Seamless 360-degree roaring dragonfire breath cone (narrow bright snout -> wide billowing impact!)
		float along = clamp(1.0 - UV.y, 0.0, 1.0);
		float ang = UV.x * 6.2831853;
		vec2 cyl_p = vec2(cos(ang) * 1.4, sin(ang) * 1.4);
		float n1 = fbm(vec2(cyl_p.x * 2.2 + cyl_p.y * 1.3, along * 4.2 - t * 1.15));
		float n2 = fbm(vec2(cyl_p.y * 3.8 - cyl_p.x * 2.1, along * 8.0 - t * 1.85));
		float turb = mix(n1, n2, 0.48);

		float snout_fade = smoothstep(0.0, 0.06, along);
		float tip_fade = 1.0 - smoothstep(0.68 + turb * 0.28, 1.02, along);
		float streak = smoothstep(0.16, 0.60, turb + (1.0 - along) * 0.44);
		shape = snout_fade * tip_fade * streak;
		heat = clamp((1.0 - along * 0.62) * 0.78 + turb * 0.42, 0.0, 1.0);
	} else {
		// Turbulent dragonfire plume & licking vertical fire tongues
		// UV.y = 1.0 at snout/base, 0.0 at fiery licking tip
		float along = clamp(1.0 - UV.y, 0.0, 1.0);
		float across = abs(UV.x - 0.5) * 2.0;

		float n1 = fbm(vec2(UV.x * 5.5, along * 3.8 - t * 0.95));
		float n2 = fbm(vec2(UV.x * 10.5 + 2.3, along * 7.5 - t * 1.55));
		float turb = mix(n1, n2, 0.48);

		float base_fade = smoothstep(0.0, 0.10, along);
		float tip_cut = 1.0 - smoothstep(0.24 + turb * 0.68, 0.98, along);
		float width_env = mix(0.84, 0.24, pow(along, 1.08)) + (turb - 0.46) * turbulence;
		float side_fade = 1.0 - smoothstep(max(0.05, width_env - 0.32), max(0.18, width_env), across);

		// Carve organic flickering flame wisps so tongues separate vividly
		float wisp_mask = smoothstep(0.20, 0.58, turb + (1.0 - along) * 0.36 - across * 0.35);
		shape = base_fade * tip_cut * side_fade * wisp_mask;

		// High-contrast temperature gradient: bright gold near snout/center -> vivid orange -> dark crimson tips
		float center_hot = (1.0 - clamp(across * 1.25, 0.0, 1.0)) * (1.0 - along * 0.68);
		heat = clamp(center_hot * 0.85 + turb * 0.45 - along * 0.22, 0.0, 1.0);
	}

	// Painterly HD-2D 4-tier flame temperature palette (dark char-crimson -> crimson -> molten orange -> blazing gold-white)
	vec3 dark_smoke = vec3(0.22, 0.05, 0.03);
	vec3 col = mix(dark_smoke, edge_color, smoothstep(0.05, 0.30, heat));
	col = mix(col, mid_color, smoothstep(0.28, 0.62, heat));
	col = mix(col, core_color, smoothstep(0.64, 0.92, heat));

	ALBEDO = col * intensity;
	ALPHA = clamp(shape * 0.94, 0.0, 0.92);
}
