shader_type spatial;
render_mode specular_schlick_ggx, cull_back;

// 5-layer world-space pixel-art terrain splat shader (10 samplers total for GL Compatibility).
// Channels: Base (1 - sum), R, G, B, A.

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec4 world_bounds = vec4(-40.0, -30.0, 0.0125, 0.0167); // (min_x, min_z, inv_span_x, inv_span_z)
uniform vec4 chunk_xform = vec4(0.0, 0.0, 0.0, 1.0); // (chunk_offset_x, chunk_offset_y, chunk_offset_z, inv_chunk_scale)

uniform sampler2D tex_base : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_r : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_g : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_b : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_a : source_color, filter_nearest, repeat_enable;

uniform sampler2D norm_base : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D norm_r : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D norm_g : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D norm_b : hint_normal, filter_nearest, repeat_enable;

uniform vec4 tint_base : source_color = vec4(1.0);
uniform vec4 tint_r : source_color = vec4(1.0);
uniform vec4 tint_g : source_color = vec4(1.0);
uniform vec4 tint_b : source_color = vec4(1.0);
uniform vec4 tint_a : source_color = vec4(1.0);

uniform vec4 avg_base : source_color = vec4(0.26, 0.34, 0.22, 1.0);
uniform vec4 avg_r : source_color = vec4(0.36, 0.27, 0.20, 1.0);
uniform vec4 avg_g : source_color = vec4(0.24, 0.30, 0.20, 1.0);
uniform vec4 avg_b : source_color = vec4(0.32, 0.32, 0.33, 1.0);
uniform vec4 avg_a : source_color = vec4(0.36, 0.36, 0.38, 1.0);

uniform vec4 uv_scales_0 = vec4(0.45, 0.55, 0.48, 0.48); // (base, r, g, b)
uniform float uv_scale_a = 0.58;
uniform int side_layer = 2; // 0=base, 1=r, 2=g, 3=b, 4=a

uniform float pixel_grid = 16.0;
uniform float wobble_world_m = 1.25;
uniform float edge_noise_amp = 0.36;
uniform float blend_sharpness = 0.50;
uniform float fusion_softness = 0.60;
uniform float seam_tint_amp = 0.14;
uniform float dist_anti_moire = 0.68;
uniform float macro_var_amp = 0.11;
uniform float normal_scale = 1.05;
uniform float base_roughness = 0.90;
uniform float wet_roughness = 0.72;
uniform int wet_layer = 3; // 0=none, 1=r, 2=g, 3=b, 4=a

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_cam_dist;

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

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.13 + vec2(7.3, 11.9)) * 0.35;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length(view_pos);
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 local_pos = (v_world_pos - chunk_xform.xyz) * chunk_xform.w;

	// Steep vertical slab walls (canal/island rims): project side texture without top-down stretching
	if (wn.y <= 0.45) {
		vec2 wall_uv = vec2(local_pos.x + local_pos.z, -local_pos.y) * 0.52;
		vec3 s_alb;
		vec3 s_nrm;
		if (side_layer == 0) {
			s_alb = texture(tex_base, wall_uv).rgb * tint_base.rgb;
			s_nrm = texture(norm_base, wall_uv).xyz * 2.0 - 1.0;
		} else if (side_layer == 1) {
			s_alb = texture(tex_r, wall_uv).rgb * tint_r.rgb;
			s_nrm = texture(norm_r, wall_uv).xyz * 2.0 - 1.0;
		} else if (side_layer == 2) {
			s_alb = texture(tex_g, wall_uv).rgb * tint_g.rgb;
			s_nrm = texture(norm_g, wall_uv).xyz * 2.0 - 1.0;
		} else if (side_layer == 4) {
			s_alb = texture(tex_a, wall_uv).rgb * tint_a.rgb;
			s_nrm = texture(norm_b, wall_uv).xyz * 2.0 - 1.0;
		} else {
			s_alb = texture(tex_b, wall_uv).rgb * tint_b.rgb;
			s_nrm = texture(norm_b, wall_uv).xyz * 2.0 - 1.0;
		}
		float depth_shade = clamp(0.76 + (local_pos.y + 1.0) * 0.18, 0.58, 1.0);
		ALBEDO = s_alb * depth_shade;
		ROUGHNESS = base_roughness;
		METALLIC = 0.04;
		vec3 wt_s = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
		vec3 wb_s = normalize(cross(wn, wt_s));
		vec3 nts_s = normalize(vec3(s_nrm.x * normal_scale, s_nrm.y * normal_scale, max(0.08, s_nrm.z)));
		vec3 w_norm_s = normalize(wt_s * nts_s.x + wb_s * nts_s.y + wn * nts_s.z);
		NORMAL = normalize((VIEW_MATRIX * vec4(w_norm_s, 0.0)).xyz);
	} else {
		vec2 wp = local_pos.xz;

		// 3-octave remapped [-1..+1] domain warp so trails, clearings & pads bend & fuse organically
		vec2 warp_macro = vec2(
			vnoise(wp * 0.16 + vec2(3.1, 1.7)) * 2.0 - 1.0,
			vnoise(wp * 0.16 + vec2(17.4, 9.2)) * 2.0 - 1.0
		);
		vec2 warp_med = vec2(
			vnoise(wp * 0.52 + vec2(8.7, 23.1)) * 2.0 - 1.0,
			vnoise(wp * 0.52 + vec2(29.3, 4.6)) * 2.0 - 1.0
		);
		vec2 warp_fine = vec2(
			vnoise(wp * 1.65 + vec2(12.5, 6.8)) * 2.0 - 1.0,
			vnoise(wp * 1.65 + vec2(21.9, 15.3)) * 2.0 - 1.0
		);
		vec2 warp = (warp_macro * 0.58 + warp_med * 0.30 + warp_fine * 0.12) * wobble_world_m;

		vec2 splat_uv = clamp((wp + warp - world_bounds.xy) * world_bounds.zw, vec2(0.002), vec2(0.998));
		vec4 sp = texture(splat_map, splat_uv);
		float wr = sp.r;
		float wg = sp.g;
		float wb = sp.b;
		float wa = sp.a;
		float w0 = max(0.0, 1.0 - (wr + wg + wb + wa));

		vec3 c0 = texture(tex_base, wp * uv_scales_0.x).rgb * tint_base.rgb;
		vec3 n0 = texture(norm_base, wp * uv_scales_0.x).xyz * 2.0 - 1.0;

		vec3 cr = c0;
		vec3 nr = vec3(0.0, 0.0, 1.0);
		if (wr > 0.004) {
			cr = texture(tex_r, wp * uv_scales_0.y).rgb * tint_r.rgb;
			nr = texture(norm_r, wp * uv_scales_0.y).xyz * 2.0 - 1.0;
		}

		vec3 cg = c0;
		vec3 ng = vec3(0.0, 0.0, 1.0);
		if (wg > 0.004) {
			cg = texture(tex_g, wp * uv_scales_0.z).rgb * tint_g.rgb;
			ng = texture(norm_g, wp * uv_scales_0.z).xyz * 2.0 - 1.0;
		}

		vec3 cb = c0;
		vec3 nb = vec3(0.0, 0.0, 1.0);
		if (wb > 0.004) {
			cb = texture(tex_b, wp * uv_scales_0.w).rgb * tint_b.rgb;
			nb = texture(norm_b, wp * uv_scales_0.w).xyz * 2.0 - 1.0;
		}

		vec3 ca = c0;
		vec3 na = vec3(0.0, 0.0, 1.0);
		if (wa > 0.004) {
			ca = texture(tex_a, wp * uv_scale_a).rgb * tint_a.rgb;
			na = texture(norm_b, wp * uv_scale_a).xyz * 2.0 - 1.0;
		}

		// Dual-scale organic patch-fusion (medium clumps + crisp pixel-quantized tufts/pebbles)
		float patch_a = (vnoise(wp * 1.35 + vec2(4.2, 8.1)) * 0.65 + vnoise(wp * 2.90 + vec2(11.3, 19.7)) * 0.35) * 2.0 - 1.0;
		float patch_b = (vnoise(wp * 1.48 + vec2(19.3, 5.7)) * 0.65 + vnoise(wp * 3.15 + vec2(7.1, 13.4)) * 0.35) * 2.0 - 1.0;

		vec2 q_wp = floor(wp * pixel_grid) / pixel_grid;
		float n_pix_a = (hash21(q_wp * 1.37) * 0.55 + vnoise(q_wp * 2.8 + vec2(4.2, 8.1)) * 0.45) * 2.0 - 1.0;
		float n_pix_b = vnoise(q_wp * 3.1 + vec2(19.3, 5.7)) * 2.0 - 1.0;

		float org_a = patch_a * 0.65 + n_pix_a * 0.35;
		float org_b = patch_b * 0.65 + n_pix_b * 0.35;

		float env0 = smoothstep(0.0, 0.28, w0) * smoothstep(1.0, 0.68, w0);
		float envr = smoothstep(0.0, 0.28, wr) * smoothstep(1.0, 0.68, wr);
		float envg = smoothstep(0.0, 0.28, wg) * smoothstep(1.0, 0.68, wg);
		float envb = smoothstep(0.0, 0.28, wb) * smoothstep(1.0, 0.68, wb);
		float enva = smoothstep(0.0, 0.28, wa) * smoothstep(1.0, 0.68, wa);

		float s0 = max(0.0, w0 + ((luma(c0) - 0.45) * 0.32 + org_a * edge_noise_amp) * env0);
		float sr = max(0.0, wr + ((luma(cr) - 0.45) * 0.32 - org_a * edge_noise_amp * 0.90 + org_b * edge_noise_amp * 0.35) * envr);
		float sg = max(0.0, wg + ((luma(cg) - 0.45) * 0.32 - org_b * edge_noise_amp) * envg);
		float sb = max(0.0, wb + ((luma(cb) - 0.45) * 0.32 + org_b * edge_noise_amp * 0.85) * envb);
		float sa = max(0.0, wa + ((luma(ca) - 0.45) * 0.32 + org_a * edge_noise_amp * 0.80) * enva);

		float m_score = max(s0, max(sr, max(sg, max(sb, sa))));
		float cut = m_score - max(0.18, blend_sharpness);

		float h0 = max(s0 - cut, 0.0) * smoothstep(0.0, 0.04, w0);
		float hr = max(sr - cut, 0.0) * smoothstep(0.0, 0.04, wr);
		float hg = max(sg - cut, 0.0) * smoothstep(0.0, 0.04, wg);
		float hb = max(sb - cut, 0.0) * smoothstep(0.0, 0.04, wb);
		float ha = max(sa - cut, 0.0) * smoothstep(0.0, 0.04, wa);
		float h_sum = max(0.0001, h0 + hr + hg + hb + ha);
		h0 /= h_sum;
		hr /= h_sum;
		hg /= h_sum;
		hb /= h_sum;
		ha /= h_sum;

		float p0 = s0 * step(0.004, w0);
		float pr = sr * step(0.004, wr);
		float pg = sg * step(0.004, wg);
		float pb = sb * step(0.004, wb);
		float pa = sa * step(0.004, wa);
		float p_sum = max(0.0001, p0 + pr + pg + pb + pa);
		p0 /= p_sum;
		pr /= p_sum;
		pg /= p_sum;
		pb /= p_sum;
		pa /= p_sum;

		float f_soft = clamp(fusion_softness, 0.0, 1.0);
		float b0 = mix(h0, p0, f_soft);
		float br = mix(hr, pr, f_soft);
		float bg = mix(hg, pg, f_soft);
		float bb = mix(hb, pb, f_soft);
		float ba = mix(ha, pa, f_soft);
		float b_sum = max(0.0001, b0 + br + bg + bb + ba);
		b0 /= b_sum;
		br /= b_sum;
		bg /= b_sum;
		bb /= b_sum;
		ba /= b_sum;

		vec3 blended_alb = c0 * b0 + cr * br + cg * bg + cb * bb + ca * ba;

		// Organic damp humus/moss seam convergence at multi-material transitions
		float dom_w = max(b0, max(br, max(bg, max(bb, ba))));
		float seam_mix = clamp((1.0 - dom_w) * 1.85, 0.0, 1.0);
		float seam_n = 0.72 + 0.56 * vnoise(wp * 2.2 + vec2(8.4, 15.1));
		blended_alb *= mix(vec3(1.0), vec3(0.86, 0.89, 0.82), seam_mix * seam_tint_amp * seam_n);

		// Zero-extra-sampler distance anti-moire (keeps < 16.5m 100% pure nearest-neighbor pixel art)
		float dist_fade = smoothstep(16.5, 38.0, v_cam_dist) * clamp(dist_anti_moire, 0.0, 0.90);
		if (dist_fade > 0.002) {
			vec3 avg_alb = (avg_base.rgb * tint_base.rgb) * b0
				+ (avg_r.rgb * tint_r.rgb) * br
				+ (avg_g.rgb * tint_g.rgb) * bg
				+ (avg_b.rgb * tint_b.rgb) * bb
				+ (avg_a.rgb * tint_a.rgb) * ba;
			float dist_detail = 0.88 + 0.24 * fbm2(wp * 0.42 + vec2(6.2, 13.4));
			blended_alb = mix(blended_alb, avg_alb * dist_detail, dist_fade);
		}

		// Macro organic mottling to break up distant tiling
		float macro_a = fbm2(wp * 0.11 + vec2(2.4, 9.7)) - 0.5;
		float macro_b = vnoise(wp * 0.29 + vec2(14.1, 6.3)) - 0.5;
		float shade_var = 1.0 + macro_a * macro_var_amp + macro_b * (macro_var_amp * 0.55);
		vec3 warm_shift = mix(vec3(0.96, 1.02, 1.03), vec3(1.04, 1.00, 0.94), clamp(macro_a + 0.5, 0.0, 1.0));
		ALBEDO = blended_alb * shade_var * mix(vec3(1.0), warm_shift, clamp(macro_var_amp * 4.0, 0.0, 0.75));

		float wet_w = (wet_layer == 1) ? br : ((wet_layer == 2) ? bg : ((wet_layer == 3) ? bb : ((wet_layer == 4) ? ba : 0.0)));
		ROUGHNESS = mix(base_roughness, wet_roughness, wet_w);
		METALLIC = 0.04;

		vec3 n_ts = n0 * b0 + nr * br + ng * bg + nb * bb + na * ba;
		n_ts.xy *= normal_scale * (1.0 - dist_fade * 0.65);
		n_ts = normalize(vec3(n_ts.x, n_ts.y, max(0.08, n_ts.z)));

		vec3 wt = normalize(vec3(1.0, 0.0, 0.0) - wn * wn.x);
		vec3 wb_tan = normalize(cross(wn, wt));
		vec3 w_norm = normalize(wt * n_ts.x + wb_tan * n_ts.y + wn * n_ts.z);
		NORMAL = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
	}
}
