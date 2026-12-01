shader_type canvas_item;

uniform float focus_y : hint_range(0.0, 1.0) = 0.50;
uniform float focus_band : hint_range(0.05, 0.5) = 0.22;
uniform float blur_strength : hint_range(0.0, 5.0) = 2.35;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.30;
uniform float warmth : hint_range(0.0, 0.3) = 0.055;
uniform float bloom_lift : hint_range(0.0, 1.0) = 0.14;
uniform float aa_strength : hint_range(0.0, 1.0) = 0.85;
uniform int cel_mode = 0; // 0 = Off, 1 = Storybook, 2 = Woodcut, 3 = Painterly Sunlit
uniform float cel_outline_strength : hint_range(0.0, 1.5) = 1.0;

float luma_of(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 sample_fxaa(sampler2D tex, vec2 uv, vec2 px) {
	vec3 rgb_m = texture(tex, uv).rgb;
	vec3 rgb_nw = texture(tex, clamp(uv + vec2(-px.x, -px.y), vec2(0.0), vec2(1.0))).rgb;
	vec3 rgb_ne = texture(tex, clamp(uv + vec2(px.x, -px.y), vec2(0.0), vec2(1.0))).rgb;
	vec3 rgb_sw = texture(tex, clamp(uv + vec2(-px.x, px.y), vec2(0.0), vec2(1.0))).rgb;
	vec3 rgb_se = texture(tex, clamp(uv + vec2(px.x, px.y), vec2(0.0), vec2(1.0))).rgb;

	float l_m = luma_of(rgb_m);
	float l_nw = luma_of(rgb_nw);
	float l_ne = luma_of(rgb_ne);
	float l_sw = luma_of(rgb_sw);
	float l_se = luma_of(rgb_se);

	float l_min = min(l_m, min(min(l_nw, l_ne), min(l_sw, l_se)));
	float l_max = max(l_m, max(max(l_nw, l_ne), max(l_sw, l_se)));
	float l_range = l_max - l_min;
	if (l_range < max(0.055, l_max * 0.14)) {
		return rgb_m;
	}

	vec2 dir;
	dir.x = -((l_nw + l_ne) - (l_sw + l_se));
	dir.y = ((l_nw + l_sw) - (l_ne + l_se));

	float dir_reduce = max((l_nw + l_ne + l_sw + l_se) * 0.03125, 0.0078125);
	float rcp_dir_min = 1.0 / (min(abs(dir.x), abs(dir.y)) + dir_reduce);
	dir = clamp(dir * rcp_dir_min, vec2(-5.0), vec2(5.0)) * px;

	vec3 rgb_a = 0.5 * (
		texture(tex, clamp(uv + dir * (1.0 / 3.0 - 0.5), vec2(0.0), vec2(1.0))).rgb +
		texture(tex, clamp(uv + dir * (2.0 / 3.0 - 0.5), vec2(0.0), vec2(1.0))).rgb
	);
	vec3 rgb_b = rgb_a * 0.5 + 0.25 * (
		texture(tex, clamp(uv + dir * -0.5, vec2(0.0), vec2(1.0))).rgb +
		texture(tex, clamp(uv + dir * 0.5, vec2(0.0), vec2(1.0))).rgb
	);

	float l_b = luma_of(rgb_b);
	vec3 aa_col = (l_b < l_min || l_b > l_max) ? rgb_a : rgb_b;
	return mix(rgb_m, aa_col, clamp(aa_strength * 0.78, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV;
	vec2 px = TEXTURE_PIXEL_SIZE;
	float dist = abs(uv.y - focus_y);
	float blur = smoothstep(focus_band, focus_band + 0.30, dist) * blur_strength;

	vec4 center = texture(TEXTURE, uv);
	vec3 base_rgb = (aa_strength > 0.01) ? sample_fxaa(TEXTURE, uv, px) : center.rgb;
	vec4 col = vec4(base_rgb, center.a);

	if (blur > 0.01) {
		float d_off = blur * 0.92;
		vec2 ox = vec2(px.x * d_off, 0.0);
		vec2 oy = vec2(0.0, px.y * d_off);
		vec2 d1 = (ox + oy) * 0.72;
		vec2 d2 = (ox - oy) * 0.72;
		vec2 o2x = ox * 1.75;
		vec2 o2y = oy * 1.75;
		vec4 accum = col * 0.20;
		accum += texture(TEXTURE, clamp(uv + ox, vec2(0.0), vec2(1.0))) * 0.10;
		accum += texture(TEXTURE, clamp(uv - ox, vec2(0.0), vec2(1.0))) * 0.10;
		accum += texture(TEXTURE, clamp(uv + oy, vec2(0.0), vec2(1.0))) * 0.10;
		accum += texture(TEXTURE, clamp(uv - oy, vec2(0.0), vec2(1.0))) * 0.10;
		accum += texture(TEXTURE, clamp(uv + d1, vec2(0.0), vec2(1.0))) * 0.07;
		accum += texture(TEXTURE, clamp(uv - d1, vec2(0.0), vec2(1.0))) * 0.07;
		accum += texture(TEXTURE, clamp(uv + d2, vec2(0.0), vec2(1.0))) * 0.07;
		accum += texture(TEXTURE, clamp(uv - d2, vec2(0.0), vec2(1.0))) * 0.07;
		accum += texture(TEXTURE, clamp(uv + o2x, vec2(0.0), vec2(1.0))) * 0.03;
		accum += texture(TEXTURE, clamp(uv - o2x, vec2(0.0), vec2(1.0))) * 0.03;
		accum += texture(TEXTURE, clamp(uv + o2y, vec2(0.0), vec2(1.0))) * 0.03;
		accum += texture(TEXTURE, clamp(uv - o2y, vec2(0.0), vec2(1.0))) * 0.03;
		col = accum;
	}

	// Experimental custom cel-shading post-process: warm ink outlines, stepped tones & cross-hatching
	float eff_bloom = bloom_lift;
	if (cel_mode > 0) {
		// Dual-tap wide gradient ignores 1px cobblestone grain while outlining 3D roofs, gables & hulls cleanly
		float step_px = (cel_mode == 2) ? 1.65 : 1.35;
		vec2 ep = px * step_px;
		vec3 tl = 0.5 * (texture(TEXTURE, clamp(uv + vec2(-ep.x, -ep.y), vec2(0.0), vec2(1.0))).rgb + texture(TEXTURE, clamp(uv + vec2(-ep.x * 0.5, -ep.y * 0.5), vec2(0.0), vec2(1.0))).rgb);
		vec3 tc = texture(TEXTURE, clamp(uv + vec2(0.0, -ep.y), vec2(0.0), vec2(1.0))).rgb;
		vec3 tr = 0.5 * (texture(TEXTURE, clamp(uv + vec2(ep.x, -ep.y), vec2(0.0), vec2(1.0))).rgb + texture(TEXTURE, clamp(uv + vec2(ep.x * 0.5, -ep.y * 0.5), vec2(0.0), vec2(1.0))).rgb);
		vec3 ml = texture(TEXTURE, clamp(uv + vec2(-ep.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
		vec3 mr = texture(TEXTURE, clamp(uv + vec2(ep.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
		vec3 bl = 0.5 * (texture(TEXTURE, clamp(uv + vec2(-ep.x, ep.y), vec2(0.0), vec2(1.0))).rgb + texture(TEXTURE, clamp(uv + vec2(-ep.x * 0.5, ep.y * 0.5), vec2(0.0), vec2(1.0))).rgb);
		vec3 bc = texture(TEXTURE, clamp(uv + vec2(0.0, ep.y), vec2(0.0), vec2(1.0))).rgb;
		vec3 br = 0.5 * (texture(TEXTURE, clamp(uv + vec2(ep.x, ep.y), vec2(0.0), vec2(1.0))).rgb + texture(TEXTURE, clamp(uv + vec2(ep.x * 0.5, ep.y * 0.5), vec2(0.0), vec2(1.0))).rgb);

		vec3 gx = -tl - 2.0 * ml - bl + tr + 2.0 * mr + br;
		vec3 gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;
		float chroma_edge = length(gx) + length(gy);
		float lum_edge = abs(luma_of(gx)) + abs(luma_of(gy));
		float edge = mix(chroma_edge * 0.65, lum_edge, 0.42);
		float lum = max(luma_of(col.rgb), 0.0001);
		// Gate faint low-chroma dark mortar lines so cobblestones stay clean
		float edge_gate = smoothstep(0.18, 0.42, lum) * 0.35 + 0.65;
		float gated_edge = edge * edge_gate;

		if (cel_mode == 1) {
			// Storybook Cel: vibrant painterly saturation + lifted 4-step toon curve + warm sepia ink
			float q = (floor(lum * 4.5 + 0.55) + 0.30) / 4.80;
			float target_l = mix(lum, q, 0.36);
			col.rgb *= clamp(target_l / lum, 0.88, 1.32);
			float avg = (col.r + col.g + col.b) / 3.0;
			col.rgb = mix(vec3(avg), col.rgb, 1.15);
			float ink = smoothstep(0.42, 0.86, gated_edge) * 0.68 * cel_outline_strength;
			col.rgb = mix(col.rgb, vec3(0.10, 0.08, 0.07), clamp(ink, 0.0, 0.82));
		} else if (cel_mode == 2) {
			// Woodcut Ink: crisp stepped tone, parchment lift, bold ink contours & selective deep-shadow hatching
			float q = (floor(lum * 4.0 + 0.52) + 0.28) / 4.30;
			float target_l = mix(lum, q, 0.50);
			col.rgb *= clamp(target_l / lum, 0.86, 1.36);
			col.rgb = mix(col.rgb, col.rgb * vec3(1.07, 1.01, 0.90), smoothstep(0.36, 0.80, lum));
			float diag1 = abs(fract((FRAGCOORD.x + FRAGCOORD.y) * 0.14) - 0.5);
			float diag2 = abs(fract((FRAGCOORD.x - FRAGCOORD.y) * 0.14) - 0.5);
			float hatch1 = (1.0 - smoothstep(0.09, 0.18, diag1)) * smoothstep(0.28, 0.10, lum);
			float hatch2 = (1.0 - smoothstep(0.09, 0.17, diag2)) * smoothstep(0.16, 0.04, lum);
			float hatch = clamp(max(hatch1 * 0.24, hatch2 * 0.30), 0.0, 0.32);
			col.rgb = mix(col.rgb, vec3(0.11, 0.10, 0.11), hatch);
			float ink = smoothstep(0.30, 0.68, gated_edge) * 0.85 * cel_outline_strength;
			col.rgb = mix(col.rgb, vec3(0.07, 0.06, 0.06), clamp(ink, 0.0, 0.88));
			eff_bloom *= 0.55;
		} else {
			// Painterly Sunlit: warm golden highlights, cool violet shadow shift, fine contour ink
			float q = (floor(lum * 3.0 + 0.55) + 0.25) / 3.25;
			float target_l = mix(lum, q, 0.30);
			col.rgb *= clamp(target_l / lum, 0.90, 1.26);
			float avg = (col.r + col.g + col.b) / 3.0;
			col.rgb = mix(vec3(avg), col.rgb, 1.18);
			vec3 shadow_col = col.rgb * vec3(0.92, 0.94, 1.10);
			vec3 sun_col = col.rgb * vec3(1.07, 1.02, 0.92);
			col.rgb = mix(shadow_col, sun_col, smoothstep(0.26, 0.62, lum));
			float ink = smoothstep(0.46, 0.90, gated_edge) * 0.45 * cel_outline_strength;
			col.rgb = mix(col.rgb, vec3(0.13, 0.10, 0.12), clamp(ink, 0.0, 0.68));
		}
	}

	// Soft warm lantern/ember highlight bloom & Octopath golden-twilight grade
	vec3 hi = max(col.rgb - vec3(0.64), vec3(0.0));
	float hi_luma = luma_of(hi);
	col.rgb += (hi + vec3(hi_luma * 0.18)) * eff_bloom * vec3(1.16, 0.98, 0.70);
	col.r += warmth * 0.42;
	col.g += warmth * 0.20;
	col.b -= warmth * 0.10;

	float rad = distance(uv, vec2(0.5, 0.5));
	float vig = smoothstep(0.42, 0.94, rad) * vignette_strength;
	col.rgb *= (1.0 - vig);
	COLOR = vec4(col.rgb, center.a);
}
