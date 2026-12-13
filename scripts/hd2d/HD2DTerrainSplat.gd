extends RefCounted

## World-space RGBA terrain splatmap rasterizer & ShaderMaterial factory for HD-2D regions.
## Paints rounded dirt roads, circular/organic clearings, meandering riverbanks,
## and FastNoiseLite meadow mottling onto an offscreen RGBA8 ImageTexture, then binds
## up to 5 tiled nearest-neighbor pixel textures + normals via `hd2d_terrain_splat.gdshader`.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

static var _splat_shader: Shader = null
static var _patch_shader: Shader = null
static var _flat_normal_tex: Texture2D = null
static var _patch_mesh_cache: Dictionary = {}
static var _patch_mat_cache: Dictionary = {}
static var _avg_color_cache: Dictionary = {}
static var _splat_mat_refs: Array[WeakRef] = []
static var _last_rain_wetness: float = 0.0


static func _get_splat_shader() -> Shader:
	if _splat_shader != null:
		return _splat_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode specular_schlick_ggx, cull_back;

// 5-layer world-space pixel-art terrain splat shader (10 samplers total for GL Compatibility).
// Channels: Base (1 - sum), R, G, B, A.
// Enhanced with derivative-aware anti-moire, biplanar cliff strata, and dynamic rain-puddle sheen.

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec4 world_bounds = vec4(-40.0, -30.0, 0.0125, 0.0167);
uniform vec4 chunk_xform = vec4(0.0, 0.0, 0.0, 1.0);

uniform sampler2D tex_base : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_r : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_g : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_b : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_a : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;

uniform sampler2D norm_base : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D norm_r : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D norm_g : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D norm_b : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;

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

uniform vec4 uv_scales_0 = vec4(0.45, 0.55, 0.48, 0.48);
uniform float uv_scale_a = 0.58;
uniform int side_layer = 2;

uniform float pixel_grid = 16.0;
uniform float wobble_world_m = 1.25;
uniform float edge_noise_amp = 0.36;
uniform float blend_sharpness = 0.50;
uniform float fusion_softness = 0.60;
uniform float seam_tint_amp = 0.14;
uniform float dist_anti_moire = 0.78;
uniform float macro_var_amp = 0.14;
uniform float normal_scale = 1.08;
uniform float base_roughness = 0.88;
uniform float wet_roughness = 0.36;
uniform int wet_layer = 3;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;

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

	// Steep vertical slab walls (canal/island rims): true biplanar projection + sedimentary strata
	if (wn.y <= 0.45) {
		float wall_h = (abs(wn.x) > abs(wn.z)) ? local_pos.z : local_pos.x;
		vec2 wall_uv = vec2(wall_h * 0.44, -local_pos.y * 0.56);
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
		float strata = sin(local_pos.y * 5.2 + fbm2(vec2(wall_h * 0.35, local_pos.y * 0.85)) * 2.6) * 0.5 + 0.5;
		vec3 strata_tint = mix(vec3(0.84, 0.86, 0.90), vec3(1.10, 1.04, 0.94), strata);
		float depth_shade = clamp(0.72 + (local_pos.y + 1.0) * 0.20, 0.54, 1.04);
		float wet_wall = mix(1.0, 0.82, rain_wetness);
		ALBEDO = s_alb * strata_tint * depth_shade * wet_wall;
		ROUGHNESS = mix(base_roughness, 0.34, rain_wetness * 0.72);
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
		blended_alb *= mix(vec3(1.0), vec3(0.84, 0.88, 0.80), seam_mix * seam_tint_amp * seam_n);

		// Hardware nearest-mipmap-anisotropic eliminates Nyquist moire while keeping close/mid
		// cobblestones & grass razor-sharp; gentle far-horizon painterly softening (> 32m).
		float dist_fade = smoothstep(32.0, 68.0, v_cam_dist) * clamp(dist_anti_moire * 0.65, 0.0, 0.65);
		if (dist_fade > 0.002) {
			vec3 avg_alb = (avg_base.rgb * tint_base.rgb) * b0
				+ (avg_r.rgb * tint_r.rgb) * br
				+ (avg_g.rgb * tint_g.rgb) * bg
				+ (avg_b.rgb * tint_b.rgb) * bb
				+ (avg_a.rgb * tint_a.rgb) * ba;
			float painterly_macro = 0.86 + 0.28 * fbm2(wp * 0.30 + vec2(6.2, 13.4));
			blended_alb = mix(blended_alb, avg_alb * painterly_macro, dist_fade);
		}

		// Rich Octopath sunlit meadow / weathered stone macro mottling
		float macro_a = fbm2(wp * 0.09 + vec2(2.4, 9.7)) - 0.5;
		float macro_b = vnoise(wp * 0.26 + vec2(14.1, 6.3)) - 0.5;
		float shade_var = 1.0 + macro_a * (macro_var_amp * 1.18) + macro_b * (macro_var_amp * 0.60);
		vec3 warm_shift = mix(vec3(0.90, 1.02, 1.04), vec3(1.10, 1.03, 0.86), clamp(macro_a + 0.5, 0.0, 1.0));
		vec3 final_alb = blended_alb * shade_var * mix(vec3(1.0), warm_shift, clamp(macro_var_amp * 4.6, 0.0, 0.86));

		// Dynamic rain wetness & world-space glistening rain puddle basins on cobbles & paths
		float wet_w = (wet_layer == 1) ? br : ((wet_layer == 2) ? bg : ((wet_layer == 3) ? bb : ((wet_layer == 4) ? ba : 0.0)));
		float puddle = 0.0;
		if (rain_wetness > 0.04) {
			float p_noise = fbm2(wp * 0.34 + vec2(11.2, 5.8));
			puddle = smoothstep(0.54, 0.72, p_noise) * rain_wetness;
			final_alb *= mix(1.0, 0.76, rain_wetness * 0.45 + puddle * 0.55);
		}

		ALBEDO = final_alb;
		float eff_rough = mix(base_roughness, wet_roughness, wet_w);
		eff_rough = mix(eff_rough, 0.14, puddle * 0.88);
		eff_rough = mix(eff_rough, max(0.28, eff_rough * 0.58), rain_wetness * (1.0 - puddle));
		ROUGHNESS = eff_rough;
		SPECULAR = mix(0.45, 0.74, max(wet_w * 0.5, puddle));
		METALLIC = 0.04;

		vec3 n_ts = n0 * b0 + nr * br + ng * bg + nb * bb + na * ba;
		// Fade nearest-neighbor normal map completely with anti-moire so grazing sun lighting
		// never produces concentric normal-map moire rings across pastures & hillsides.
		float n_keep = pow(clamp(1.0 - dist_fade, 0.0, 1.0), 1.65);
		n_ts.xy *= normal_scale * n_keep * (1.0 - puddle * 0.82);
		n_ts = normalize(vec3(n_ts.x, n_ts.y, max(0.08, n_ts.z)));

		vec3 wt = normalize(vec3(1.0, 0.0, 0.0) - wn * wn.x);
		vec3 wb_tan = normalize(cross(wn, wt));
		vec3 w_norm = normalize(wt * n_ts.x + wb_tan * n_ts.y + wn * n_ts.z);
		NORMAL = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
	}
}
"""
	_splat_shader = sh
	return _splat_shader


static func update_wetness(wetness: float) -> void:
	var w: float = clampf(wetness, 0.0, 1.0)
	if absf(w - _last_rain_wetness) < 0.02:
		return
	_last_rain_wetness = w
	var alive: Array[WeakRef] = []
	for wr in _splat_mat_refs:
		var obj = wr.get_ref()
		if obj is ShaderMaterial:
			(obj as ShaderMaterial).set_shader_parameter("rain_wetness", w)
			alive.append(wr)
	_splat_mat_refs = alive


static func _get_patch_shader() -> Shader:
	if _patch_shader == null:
		_patch_shader = load("res://assets/shaders/hd2d_feathered_patch.gdshader")
	return _patch_shader


static func _get_flat_normal_tex() -> Texture2D:
	if _flat_normal_tex != null:
		return _flat_normal_tex
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 1.0, 1.0))
	img.generate_mipmaps()
	_flat_normal_tex = ImageTexture.create_from_image(img)
	return _flat_normal_tex


class SplatCanvas extends RefCounted:
	var world_rect: Rect2
	var width: int
	var height: int
	var bytes: PackedByteArray
	var _sx: float
	var _sy: float

	func _init(p_world_rect: Rect2, p_width: int = 256, p_height: int = 192) -> void:
		world_rect = p_world_rect
		width = maxi(16, p_width)
		height = maxi(16, p_height)
		bytes = PackedByteArray()
		bytes.resize(width * height * 4)
		bytes.fill(0)
		_sx = float(width) / maxf(1.0, world_rect.size.x)
		_sy = float(height) / maxf(1.0, world_rect.size.y)

	func _world_to_px(p: Vector2) -> Vector2:
		return Vector2((p.x - world_rect.position.x) * _sx, (p.y - world_rect.position.y) * _sy)

	func _px_to_world(ix: int, iy: int) -> Vector2:
		return Vector2(
			world_rect.position.x + (float(ix) + 0.5) / _sx,
			world_rect.position.y + (float(iy) + 0.5) / _sy
		)

	static func _smooth01(e0: float, e1: float, x: float) -> float:
		if is_equal_approx(e0, e1):
			return 1.0 if x >= e1 else 0.0
		var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)

	func _write_max(ix: int, iy: int, ch: int, val_f: float) -> void:
		if val_f <= 0.002:
			return
		var idx := (iy * width + ix) * 4 + ch
		var v := clampi(int(roundf(val_f * 255.0)), 0, 255)
		if v > bytes[idx]:
			bytes[idx] = v

	func _write_erase(ix: int, iy: int, ch: int, keep_f: float) -> void:
		var idx := (iy * width + ix) * 4 + ch
		var cur := bytes[idx]
		if cur == 0:
			return
		bytes[idx] = clampi(int(roundf(float(cur) * keep_f)), 0, 255)

	func paint_rect(rect: Rect2, ch: int, strength: float = 1.0, feather_px: float = 24.0, corner_r: float = 14.0) -> void:
		if ch < 0 or ch > 3 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var g_rect := rect.grow(feather_px + 2.0)
		var p_min := _world_to_px(g_rect.position)
		var p_max := _world_to_px(g_rect.end)
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)

		var cr := minf(corner_r, minf(rect.size.x, rect.size.y) * 0.45)
		var ctr := rect.get_center()
		var half_ext := rect.size * 0.5 - Vector2(cr, cr)
		var f_span := maxf(1.0, feather_px)

		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy_box := absf(wy - ctr.y) - half_ext.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var dx_box := absf(wx - ctr.x) - half_ext.x
				var out_d := Vector2(maxf(dx_box, 0.0), maxf(dy_box, 0.0)).length() + minf(maxf(dx_box, dy_box), 0.0) - cr
				if out_d >= f_span * 0.5:
					continue
				var w := 1.0 - _smooth01(-f_span * 0.5, f_span * 0.5, out_d)
				_write_max(ix, iy, ch, w * strength)

	func erase_rect(rect: Rect2, ch: int, feather_px: float = 14.0, corner_r: float = 10.0) -> void:
		if ch < 0 or ch > 3 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var g_rect := rect.grow(feather_px + 2.0)
		var p_min := _world_to_px(g_rect.position)
		var p_max := _world_to_px(g_rect.end)
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)

		var cr := minf(corner_r, minf(rect.size.x, rect.size.y) * 0.45)
		var ctr := rect.get_center()
		var half_ext := rect.size * 0.5 - Vector2(cr, cr)
		var f_span := maxf(1.0, feather_px)

		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy_box := absf(wy - ctr.y) - half_ext.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var dx_box := absf(wx - ctr.x) - half_ext.x
				var out_d := Vector2(maxf(dx_box, 0.0), maxf(dy_box, 0.0)).length() + minf(maxf(dx_box, dy_box), 0.0) - cr
				if out_d >= f_span * 0.5:
					continue
				var keep := _smooth01(-f_span * 0.5, f_span * 0.5, out_d)
				_write_erase(ix, iy, ch, keep)

	func paint_circle(center: Vector2, radius: float, ch: int, strength: float = 1.0, feather_px: float = 28.0) -> void:
		if ch < 0 or ch > 3 or radius <= 0.0:
			return
		var f_span := maxf(1.0, feather_px)
		var outer := radius + f_span * 0.5
		var p_min := _world_to_px(center - Vector2(outer, outer))
		var p_max := _world_to_px(center + Vector2(outer, outer))
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)

		var inner := radius - f_span * 0.5
		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy := wy - center.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var d := sqrt((wx - center.x) * (wx - center.x) + dy * dy)
				if d >= outer:
					continue
				var w := 1.0 - _smooth01(inner, outer, d)
				_write_max(ix, iy, ch, w * strength)

	func paint_ring(center: Vector2, inner_r: float, outer_r: float, ch: int, strength: float = 1.0, feather_px: float = 20.0) -> void:
		if ch < 0 or ch > 3 or outer_r <= inner_r:
			return
		var pad := feather_px * 0.5
		var lim := outer_r + pad
		var p_min := _world_to_px(center - Vector2(lim, lim))
		var p_max := _world_to_px(center + Vector2(lim, lim))
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)
		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy := wy - center.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var d := sqrt((wx - center.x) * (wx - center.x) + dy * dy)
				if d <= inner_r - pad or d >= lim:
					continue
				var w := _smooth01(inner_r - pad, inner_r + pad, d) * (1.0 - _smooth01(outer_r - pad, lim, d))
				_write_max(ix, iy, ch, w * strength)

	func paint_polyline(pts: PackedVector2Array, half_w: float, ch: int, strength: float = 1.0, feather_px: float = 24.0) -> void:
		if ch < 0 or ch > 3 or pts.size() < 2:
			return
		var f_span := maxf(1.0, feather_px)
		var outer := half_w + f_span * 0.5
		var inner := half_w - f_span * 0.5
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var p_min := _world_to_px(Vector2(minf(a.x, b.x) - outer, minf(a.y, b.y) - outer))
			var p_max := _world_to_px(Vector2(maxf(a.x, b.x) + outer, maxf(a.y, b.y) + outer))
			var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
			var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
			var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
			var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)
			for iy in range(y0, y1 + 1):
				var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
				for ix in range(x0, x1 + 1):
					var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
					var p := Vector2(wx, wy)
					var cp := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := p.distance_to(cp)
					if d >= outer:
						continue
					var w := 1.0 - _smooth01(inner, outer, d)
					_write_max(ix, iy, ch, w * strength)

	func erase_polyline(pts: PackedVector2Array, half_w: float, ch: int, feather_px: float = 14.0) -> void:
		if ch < 0 or ch > 3 or pts.size() < 2:
			return
		var f_span := maxf(1.0, feather_px)
		var outer := half_w + f_span * 0.5
		var inner := half_w - f_span * 0.5
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var p_min := _world_to_px(Vector2(minf(a.x, b.x) - outer, minf(a.y, b.y) - outer))
			var p_max := _world_to_px(Vector2(maxf(a.x, b.x) + outer, maxf(a.y, b.y) + outer))
			var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
			var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
			var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
			var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)
			for iy in range(y0, y1 + 1):
				var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
				for ix in range(x0, x1 + 1):
					var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
					var p := Vector2(wx, wy)
					var cp := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := p.distance_to(cp)
					if d >= outer:
						continue
					var keep := _smooth01(inner, outer, d)
					_write_erase(ix, iy, ch, keep)

	func paint_mottle(ch: int, strength: float = 0.65, frequency: float = 0.008, threshold: float = 0.50, seed_val: int = 101) -> void:
		if ch < 0 or ch > 3:
			return
		var noise := FastNoiseLite.new()
		noise.seed = seed_val
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.frequency = frequency * (world_rect.size.x / float(width))
		noise.fractal_octaves = 2
		var nimg := noise.get_image(width, height, false, false)
		if nimg == null:
			return
		var ndata := nimg.get_data()
		var thr_hi := clampf(threshold + 0.18, threshold + 0.02, 0.99)
		var total_px := width * height
		for p_i in range(total_px):
			var n_val := float(ndata[p_i]) / 255.0
			if n_val <= threshold:
				continue
			var w := _smooth01(threshold, thr_hi, n_val) * strength
			var b_idx := p_i * 4 + ch
			var v := clampi(int(roundf(w * 255.0)), 0, 255)
			if v > bytes[b_idx]:
				bytes[b_idx] = v

	func build_texture(soften: bool = false) -> ImageTexture:
		var total_px := width * height
		for p_i in range(total_px):
			var o := p_i * 4
			var r := bytes[o]
			var g := bytes[o + 1]
			var b := bytes[o + 2]
			var a := bytes[o + 3]
			var sum := r + g + b + a
			if sum > 255:
				var inv := 255.0 / float(sum)
				bytes[o] = int(floorf(float(r) * inv))
				bytes[o + 1] = int(floorf(float(g) * inv))
				bytes[o + 2] = int(floorf(float(b) * inv))
				bytes[o + 3] = int(floorf(float(a) * inv))
		var img := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, bytes)
		if soften:
			var sw := maxi(16, int(roundf(float(width) * 0.58)))
			var sh := maxi(16, int(roundf(float(height) * 0.58)))
			img.resize(sw, sh, Image.INTERPOLATE_BILINEAR)
			img.resize(width, height, Image.INTERPOLATE_CUBIC)
		return ImageTexture.create_from_image(img)


static func _get_avg_color(tex_path: String) -> Color:
	if tex_path.is_empty():
		return Color(0.32, 0.34, 0.30, 1.0)
	if _avg_color_cache.has(tex_path):
		return _avg_color_cache[tex_path]
	var abs_path := ProjectSettings.globalize_path(tex_path)
	if not FileAccess.file_exists(abs_path):
		var fb := Color(0.32, 0.34, 0.30, 1.0)
		_avg_color_cache[tex_path] = fb
		return fb
	var img := Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		var fb2 := Color(0.32, 0.34, 0.30, 1.0)
		_avg_color_cache[tex_path] = fb2
		return fb2
	var w := img.get_width()
	var h := img.get_height()
	var sum_r := 0.0
	var sum_g := 0.0
	var sum_b := 0.0
	var cnt := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := img.get_pixel(x, y)
			sum_r += c.r
			sum_g += c.g
			sum_b += c.b
			cnt += 1
	var avg := Color(sum_r / float(cnt), sum_g / float(cnt), sum_b / float(cnt), 1.0) if cnt > 0 else Color(0.32, 0.34, 0.30, 1.0)
	_avg_color_cache[tex_path] = avg
	return avg


static func _load_norm_or_flat(tex_path: String, gen_mipmaps: bool = false) -> Texture2D:
	if not tex_path.is_empty():
		var ntex := HD2DLib.load_png(tex_path.get_basename() + "_n.png", gen_mipmaps)
		if ntex != null:
			return ntex
	return _get_flat_normal_tex()


static func create_material(
	splat_tex: ImageTexture,
	world_rect: Rect2,
	origin_2d: Vector2,
	px_per_m: float,
	cfg: Dictionary
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_splat_shader()
	mat.set_shader_parameter("splat_map", splat_tex)

	var bounds := Vector4(
		(world_rect.position.x - origin_2d.x) / px_per_m,
		(world_rect.position.y - origin_2d.y) / px_per_m,
		px_per_m / maxf(1.0, world_rect.size.x),
		px_per_m / maxf(1.0, world_rect.size.y)
	)
	mat.set_shader_parameter("world_bounds", bounds)
	mat.set_shader_parameter("chunk_xform", Vector4(0.0, 0.0, 0.0, 1.0))

	var p_base: String = str(cfg.get("tex_base", "res://assets/hd2d/textures/tex_fen_moss.png"))
	var p_r: String = str(cfg.get("tex_r", p_base))
	var p_g: String = str(cfg.get("tex_g", p_base))
	var p_b: String = str(cfg.get("tex_b", p_base))
	var p_a: String = str(cfg.get("tex_a", p_base))

	mat.set_shader_parameter("tex_base", HD2DLib.load_png(p_base, true))
	mat.set_shader_parameter("tex_r", HD2DLib.load_png(p_r, true))
	mat.set_shader_parameter("tex_g", HD2DLib.load_png(p_g, true))
	mat.set_shader_parameter("tex_b", HD2DLib.load_png(p_b, true))
	mat.set_shader_parameter("tex_a", HD2DLib.load_png(p_a, true))

	mat.set_shader_parameter("norm_base", _load_norm_or_flat(p_base, true))
	mat.set_shader_parameter("norm_r", _load_norm_or_flat(p_r, true))
	mat.set_shader_parameter("norm_g", _load_norm_or_flat(p_g, true))
	mat.set_shader_parameter("norm_b", _load_norm_or_flat(p_b, true))

	mat.set_shader_parameter("tint_base", Color(cfg.get("tint_base", Color.WHITE)))
	mat.set_shader_parameter("tint_r", Color(cfg.get("tint_r", Color.WHITE)))
	mat.set_shader_parameter("tint_g", Color(cfg.get("tint_g", Color.WHITE)))
	mat.set_shader_parameter("tint_b", Color(cfg.get("tint_b", Color.WHITE)))
	mat.set_shader_parameter("tint_a", Color(cfg.get("tint_a", Color.WHITE)))

	mat.set_shader_parameter("avg_base", _get_avg_color(p_base))
	mat.set_shader_parameter("avg_r", _get_avg_color(p_r))
	mat.set_shader_parameter("avg_g", _get_avg_color(p_g))
	mat.set_shader_parameter("avg_b", _get_avg_color(p_b))
	mat.set_shader_parameter("avg_a", _get_avg_color(p_a))

	mat.set_shader_parameter("uv_scales_0", Vector4(
		float(cfg.get("uv_base", 0.45)),
		float(cfg.get("uv_r", 0.55)),
		float(cfg.get("uv_g", 0.48)),
		float(cfg.get("uv_b", 0.48))
	))
	mat.set_shader_parameter("uv_scale_a", float(cfg.get("uv_a", 0.58)))
	mat.set_shader_parameter("side_layer", int(cfg.get("side_layer", 3)))
	mat.set_shader_parameter("pixel_grid", float(cfg.get("pixel_grid", 16.0)))
	mat.set_shader_parameter("wobble_world_m", float(cfg.get("wobble_world_m", 1.25)))
	mat.set_shader_parameter("edge_noise_amp", float(cfg.get("edge_noise_amp", 0.36)))
	mat.set_shader_parameter("blend_sharpness", float(cfg.get("blend_sharpness", 0.50)))
	mat.set_shader_parameter("fusion_softness", float(cfg.get("fusion_softness", 0.60)))
	mat.set_shader_parameter("seam_tint_amp", float(cfg.get("seam_tint_amp", 0.14)))
	mat.set_shader_parameter("dist_anti_moire", float(cfg.get("dist_anti_moire", 0.78)))
	mat.set_shader_parameter("macro_var_amp", float(cfg.get("macro_var_amp", 0.14)))
	mat.set_shader_parameter("normal_scale", float(cfg.get("normal_scale", 1.08)))
	mat.set_shader_parameter("base_roughness", float(cfg.get("base_roughness", 0.88)))
	mat.set_shader_parameter("wet_roughness", float(cfg.get("wet_roughness", 0.36)))
	mat.set_shader_parameter("wet_layer", int(cfg.get("wet_layer", 3)))
	mat.set_shader_parameter("rain_wetness", _last_rain_wetness)
	_splat_mat_refs.append(weakref(mat))
	return mat


static func make_feathered_patch_mesh(
	center_3d: Vector3,
	size_m: Vector2,
	tex_path: String,
	uv_dens: float = 0.58,
	tint: Color = Color.WHITE,
	feather_uv: float = 0.34
) -> MeshInstance3D:
	var key := "%.2f|%.2f" % [size_m.x, size_m.y]
	var pm: PlaneMesh = _patch_mesh_cache.get(key)
	if pm == null:
		pm = PlaneMesh.new()
		pm.size = size_m
		_patch_mesh_cache[key] = pm

	var mkey := "%s|%.2f|%s|%.2f" % [tex_path, uv_dens, tint.to_html(false), feather_uv]
	var mat: ShaderMaterial = _patch_mat_cache.get(mkey)
	if mat == null:
		if _patch_mat_cache.size() >= 256:
			_patch_mat_cache.clear()
		mat = ShaderMaterial.new()
		mat.shader = _get_patch_shader()
		mat.set_shader_parameter("albedo_tex", HD2DLib.load_png(tex_path, false))
		mat.set_shader_parameter("normal_tex", _load_norm_or_flat(tex_path))
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("uv_density", uv_dens)
		mat.set_shader_parameter("feather_uv", feather_uv)
		_patch_mat_cache[mkey] = mat

	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = center_3d
	return mi


static func apply_chunk_transform(root: Node, chunk_pos: Vector3, chunk_scale: float = 1.0) -> void:
	if root == null:
		return
	var splat_sh := _get_splat_shader()
	if splat_sh == null:
		return
	var inv_scale: float = 1.0 / maxf(0.0001, chunk_scale)
	var xform_v := Vector4(chunk_pos.x, chunk_pos.y, chunk_pos.z, inv_scale)
	var visited_mats: Dictionary = {}
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		if n == null or n.is_queued_for_deletion():
			continue
		for ch in n.get_children():
			queue.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			if sm.shader == splat_sh and not visited_mats.has(sm.get_instance_id()):
				sm.set_shader_parameter("chunk_xform", xform_v)
				visited_mats[sm.get_instance_id()] = true
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is ShaderMaterial:
					var sm2 := mat as ShaderMaterial
					if sm2.shader == splat_sh and not visited_mats.has(sm2.get_instance_id()):
						sm2.set_shader_parameter("chunk_xform", xform_v)
						visited_mats[sm2.get_instance_id()] = true
