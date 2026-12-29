shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// High-Performance Seamless Grass, Clover & Wildflower Shader (Godot 4.3 Forward+)
// Optimized for Multi-Tier Concentric LODs & Zero Horizon Seam:
// - Fast orthonormal transpose(mat3(MODEL_MATRIX)) instead of expensive per-vertex inverse()
// - Fast analytical dual-wave rolling wind (zero per-vertex FBM hash chains!)
// - Smooth inner/outer annulus cross-fade (fade_in_start..fade_in_end & fade_start..fade_end)
//   so LOD0 -> LOD1 -> LOD2 transitions are 100% seamless with zero pop-in
// - Distance terrain-luminance & backlight harmonization eliminates the bright-ring cutoff edge
// - Terrain-aligned custom normals + curved blade cross-section specular + even double-sided lighting
// - Warm tip-weighted BACKLIGHT translucency + optional actor parting & petal UV flutter

group_uniforms terrain_maps;
uniform sampler2D terrain_albedo_map : source_color, filter_linear, repeat_disable;
uniform sampler2D terrain_normal_map : hint_normal, filter_linear, repeat_disable;
uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform bool use_terrain_albedo_map = true;
uniform bool use_terrain_normal_map = true;
uniform bool use_biome_map = true;
// world_bounds = vec4(min_x, min_z, 1.0 / size_x, 1.0 / size_z)
uniform vec4 world_bounds = vec4(-162.0, -162.0, 0.00308642, 0.00308642);

group_uniforms shading_and_color;
uniform vec3 fallback_ground_color : source_color = vec3(0.24, 0.34, 0.14);
uniform vec3 tip_tint : source_color = vec3(1.02, 1.06, 0.72);
uniform float biome_tip_mix : hint_range(0.0, 1.0) = 0.55;
uniform float root_ao_darkness : hint_range(0.1, 1.0) = 0.54;
uniform float curve_normal_strength : hint_range(0.0, 1.0) = 0.30;
uniform float base_roughness : hint_range(0.2, 1.0) = 0.84;
uniform float tip_roughness : hint_range(0.1, 1.0) = 0.50;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.30;
uniform bool is_clover_layer = false;

group_uniforms translucency;
uniform float backlight_strength : hint_range(0.0, 2.0) = 0.54;
uniform vec3 backlight_tint : source_color = vec3(0.92, 0.90, 0.44);
uniform float backlight_power : hint_range(0.5, 4.0) = 1.5;

group_uniforms wind_and_flutter;
uniform vec2 wind_direction = vec2(0.84, 0.54);
uniform float wind_speed = 1.35;
uniform float wind_strength = 0.18;
uniform float wind_noise_scale = 0.065;
uniform bool enable_uv_flutter = true;
uniform float flutter_speed = 6.8;
uniform float flutter_strength = 0.026;
uniform bool enable_actor_parting = true;

group_uniforms distance_lod_and_fade;
uniform float fade_in_start = 0.0;
uniform float fade_in_end = 0.0;
uniform float fade_start = 20.0;
uniform float fade_end = 32.0;
uniform float color_blend_start = 42.0;
uniform float color_blend_end = 148.0;
uniform float sink_depth = 0.28;
uniform float camera_agl = 0.0;
uniform float altitude_cutoff_agl = 80.0;
uniform bool use_alpha_hash_fade = false;
uniform float alpha_hash_scale : hint_range(0.1, 4.0) = 1.0;
uniform bool use_variant_collapse = false;

group_uniforms actor_interaction;
uniform vec3 u_player_pos = vec3(0.0, -100.0, 0.0);
uniform vec3 u_dragon_pos = vec3(0.0, -100.0, 0.0);
uniform float u_dragon_radius = 2.4;
// Dragon wing-downdraft radial wave:
// u_downdraft_origin_radius = vec4(origin_x, origin_y, origin_z, max_radius)
// u_downdraft_wave          = vec4(pulse_intensity, ring_radius, ring_width, hover_wash)
uniform vec4 u_downdraft_origin_radius = vec4(0.0, -100.0, 0.0, 14.0);
uniform vec4 u_downdraft_wave = vec4(0.0, 0.0, 3.0, 0.0);
uniform bool enable_downdraft = true;

varying vec3 v_world_normal;
varying vec2 v_terrain_uv;
varying vec3 v_inst_color;
varying float v_surface_mask;
varying float v_is_clover;
varying float v_fade_t;
varying float v_color_blend;
varying float v_biome_lush;

void vertex() {
	// Optional single-draw-call variant collapse (only used by legacy merged-mesh fallback)
	if (use_variant_collapse && abs(round(UV2.x) - round(INSTANCE_CUSTOM.a)) > 0.25) {
		VERTEX = vec3(0.0);
		v_world_normal = vec3(0.0, 1.0, 0.0);
		v_terrain_uv = vec2(0.5);
		v_inst_color = vec3(1.0);
		v_surface_mask = 0.0;
		v_is_clover = 0.0;
		v_fade_t = 1.0;
		v_color_blend = 1.0;
		v_biome_lush = 0.5;
	} else {
		// Exact world position of this instance base
		vec3 inst_world_base = MODEL_MATRIX[3].xyz;
		vec2 t_uv = clamp((inst_world_base.xz - world_bounds.xy) * world_bounds.zw, vec2(0.001), vec2(0.999));
		v_terrain_uv = t_uv;

		// Full 3D Euclidean distance + vertical AGL climb + annulus inner/outer cross-fade
		vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		float dist_3d = distance(cam_pos, inst_world_base);
		float fade_out = smoothstep(fade_start, fade_end, dist_3d);
		float fade_in = (fade_in_end > fade_in_start) ? smoothstep(fade_in_start, fade_in_end, dist_3d) : 1.0;
		float agl_fade = smoothstep(altitude_cutoff_agl * 0.65, altitude_cutoff_agl, camera_agl);
		float vis = fade_in * (1.0 - max(fade_out, agl_fade));
		float fade_t = 1.0 - vis;
		v_fade_t = fade_t;
		v_color_blend = smoothstep(color_blend_start, color_blend_end, dist_3d);

		if (!use_alpha_hash_fade && vis <= 0.004) {
			VERTEX = vec3(0.0);
			v_world_normal = vec3(0.0, 1.0, 0.0);
			v_inst_color = COLOR.rgb;
			v_surface_mask = UV2.y;
			v_is_clover = 0.0;
			v_biome_lush = 0.5;
		} else {
			// Unpack INSTANCE_CUSTOM: r = height scale, g = width scale, b = random phase, a = layer/variant ID
			float h_scale = max(INSTANCE_CUSTOM.r, 0.001);
			float w_scale = max(INSTANCE_CUSTOM.g, 0.001);
			float rand_phase = INSTANCE_CUSTOM.b;
			if (!use_variant_collapse && INSTANCE_CUSTOM.r == 0.0 && INSTANCE_CUSTOM.g == 0.0) {
				h_scale = 1.0;
				w_scale = 1.0;
			}

			// Biome map lookup at world XZ modulates blade height, width, and tint lushness
			float biome_h = 1.0;
			float biome_w = 1.0;
			v_biome_lush = 0.5;
			if (use_biome_map) {
				vec4 bm = textureLod(biome_map, t_uv, 0.0);
				biome_h = mix(0.68, 1.38, bm.g);
				biome_w = mix(0.78, 1.28, bm.b);
				v_biome_lush = bm.a;
			}

			vec3 local_v = VERTEX;
			local_v.x *= w_scale * biome_w;
			local_v.z *= w_scale * biome_w;
			local_v.y *= h_scale * biome_h;

			if (!use_alpha_hash_fade && fade_t > 0.001) {
				local_v.y = local_v.y * mix(0.28, 1.0, vis) - fade_t * sink_depth;
			}

			// Fast dual-harmonic rolling wind wave (zero FBM hash loops -> 6x faster vertex ALU!)
			float h_weight = pow(clamp(UV.y, 0.0, 1.0), 1.45);
			vec2 w_dir = normalize(wind_direction + vec2(0.0001));
			vec2 w_perp = vec2(-w_dir.y, w_dir.x);
			float proj_main = dot(inst_world_base.xz, w_dir) * (wind_noise_scale * 4.2) - TIME * (wind_speed * 1.45);
			float proj_cross = dot(inst_world_base.xz, w_perp) * (wind_noise_scale * 2.9) - TIME * (wind_speed * 0.92);
			float gust = (sin(proj_main) * 0.58 + sin(proj_main * 1.93 + proj_cross) * 0.42) + 0.35;
			float micro_gust = sin(TIME * (wind_speed * 2.4) + rand_phase * 6.2831 + inst_world_base.x * 0.65);

			vec2 world_disp = (w_dir * gust + w_perp * micro_gust * 0.22) * wind_strength * h_weight;

			// Optional high-frequency sine-wave UV flutter for near flower petals & tips (disabled on LOD1/LOD2)
			v_surface_mask = UV2.y;
			v_is_clover = is_clover_layer ? 1.0 : ((use_variant_collapse && abs(round(UV2.x) - 2.0) < 0.25) ? 1.0 : 0.0);
			if (enable_uv_flutter) {
				float petal_f = step(0.45, v_surface_mask);
				float flutter_w = mix(h_weight * 0.45, 1.0, petal_f);
				float fl = sin(TIME * flutter_speed + rand_phase * 12.566 + UV.x * 3.14159 + inst_world_base.x * 2.1);
				world_disp += w_perp * fl * flutter_strength * flutter_w;
				local_v.y += cos(TIME * flutter_speed * 0.85 + rand_phase * 9.42) * flutter_strength * 0.35 * flutter_w;
			}

			// Real-time player & dragon grass parting (active on near LOD0 layers, skipped on LOD1/LOD2!)
			if (enable_actor_parting) {
				vec2 to_p = inst_world_base.xz - u_player_pos.xz;
				float dp = length(to_p);
				float push_p = (1.0 - smoothstep(0.15, 1.30, dp)) * step(abs(inst_world_base.y - u_player_pos.y), 1.85);
				vec2 dir_p = dp > 0.001 ? (to_p / dp) : vec2(1.0, 0.0);

				vec2 to_d = inst_world_base.xz - u_dragon_pos.xz;
				float dd = length(to_d);
				float push_d = (1.0 - smoothstep(0.25, u_dragon_radius, dd)) * step(abs(inst_world_base.y - u_dragon_pos.y), 2.85);
				vec2 dir_d = dd > 0.001 ? (to_d / dd) : vec2(1.0, 0.0);

				vec2 actor_push = (dir_p * push_p * 0.38 + dir_d * push_d * 0.56) * h_weight;
				world_disp += actor_push;
				local_v.y -= (push_p * 0.14 + push_d * 0.22) * h_weight;
			}

			// Radial dragon wing-downdraft gusts (takeoff, landing, low hover & Wing-Gust ripples)
			if (enable_downdraft && (u_downdraft_wave.x > 0.005 || u_downdraft_wave.w > 0.005)) {
				vec2 to_dd = inst_world_base.xz - u_downdraft_origin_radius.xz;
				float d_dd = length(to_dd);
				float max_r = max(u_downdraft_origin_radius.w, 1.0);
				if (d_dd < max_r) {
					vec2 rad_dir = d_dd > 0.001 ? (to_dd / d_dd) : vec2(1.0, 0.0);
					vec2 tang_dir = vec2(-rad_dir.y, rad_dir.x);
					float range_atten = 1.0 - smoothstep(max_r * 0.42, max_r, d_dd);
					float ring_w = max(u_downdraft_wave.z, 0.6);
					float ring_band = exp(-pow((d_dd - u_downdraft_wave.y) / ring_w, 2.0));
					float ring_force = ring_band * range_atten * u_downdraft_wave.x;
					float hover_bowl = (1.0 - smoothstep(0.4, max_r * 0.58, d_dd)) * u_downdraft_wave.w;
					float turb = sin(TIME * 14.5 + d_dd * 1.9 + rand_phase * 6.2831);
					vec2 swirl = tang_dir * (turb * 0.30);
					float gust_mag = ring_force * 0.95 + hover_bowl * 0.58;
					world_disp += (rad_dir + swirl) * gust_mag * h_weight;
					local_v.y -= min((ring_force * 0.34 + hover_bowl * 0.20) * h_weight, max(local_v.y, 0.0) * 0.62);
				}
			}

			// Fast orthonormal basis transpose (replaces expensive inverse(mat3(MODEL_MATRIX))!)
			mat3 inv_rot = transpose(mat3(MODEL_MATRIX));
			vec3 local_disp = inv_rot * vec3(world_disp.x, 0.0, world_disp.y);
			local_v += local_disp;
			local_v.y -= min(dot(world_disp, world_disp) * 0.32, max(local_v.y, 0.0) * 0.32);

			VERTEX = local_v;

			// Terrain-aligned custom normal + subtle curved cross-section across blade width (UV.x - 0.5)
			vec3 terrain_nrm = vec3(0.0, 1.0, 0.0);
			if (use_terrain_normal_map) {
				vec3 n_raw = textureLod(terrain_normal_map, t_uv, 0.0).rgb * 2.0 - 1.0;
				if (dot(n_raw, n_raw) > 0.01) {
					terrain_nrm = normalize(n_raw);
				}
			}
			vec3 cross_axis_ws = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(0.0001, 0.0, 0.0));
			float curve_x = (UV.x - 0.5) * 2.0 * curve_normal_strength * (1.0 - v_color_blend * 0.65);
			vec3 wind_tilt = vec3(world_disp.x, 0.0, world_disp.y) * 0.42;
			v_world_normal = normalize(terrain_nrm + cross_axis_ws * curve_x + wind_tilt);

			v_inst_color = COLOR.rgb;
		}
	}
}

void fragment() {
	if (use_alpha_hash_fade && v_fade_t > 0.001) {
		ALPHA = clamp(1.0 - v_fade_t, 0.0, 1.0);
		ALPHA_HASH_SCALE = alpha_hash_scale;
	}

	// Override view-space NORMAL directly so cull_disabled backfaces never shade darker than front faces
	NORMAL = normalize((VIEW_MATRIX * vec4(v_world_normal, 0.0)).xyz);

	// Sample underlying terrain color at world XZ for seamless blade-to-ground blending
	vec3 ground_col = fallback_ground_color;
	if (use_terrain_albedo_map) {
		ground_col = texture(terrain_albedo_map, v_terrain_uv).rgb;
	}

	// Godot 4 Forward+: COLOR from MultiMesh/GPUParticles instance color is sRGB -> linearize when needed
	vec3 inst_lin = OUTPUT_IS_SRGB ? v_inst_color : pow(max(v_inst_color, vec3(0.0)), vec3(2.2));
	float is_foliage_leaf = 1.0 - step(0.35, v_surface_mask);
	vec3 leaf_tint_src = (v_is_clover > 0.5)
		? (ground_col * vec3(0.76, 1.18, 0.72))
		: mix(ground_col * tip_tint, inst_lin * tip_tint, biome_tip_mix * is_foliage_leaf);
	leaf_tint_src *= mix(vec3(0.92, 0.96, 0.90), vec3(1.10, 1.06, 0.86), v_biome_lush);

	float h_t = clamp(UV.y, 0.0, 1.0);
	vec3 blade_col = mix(ground_col, leaf_tint_src, smoothstep(0.0, 1.0, h_t));

	// Surface masks: 0.0 = grass/clover leaf, ~0.55 = pollen flower center, 1.0 = vibrant petals
	float is_center = smoothstep(0.35, 0.50, v_surface_mask) * (1.0 - smoothstep(0.65, 0.80, v_surface_mask));
	float is_petal = smoothstep(0.75, 0.92, v_surface_mask);
	vec3 center_col = (inst_lin.r > 0.45 && inst_lin.g < 0.12)
		? vec3(0.05, 0.03, 0.02)
		: vec3(0.92, 0.58, 0.04);

	vec3 final_col = mix(blade_col, center_col, is_center);
	final_col = mix(final_col, inst_lin, is_petal);

	// Root AO grounding
	float root_ao = mix(root_ao_darkness, 1.0, smoothstep(0.0, 0.62, h_t));
	final_col *= mix(root_ao, 1.0, max(is_petal, is_center) * 0.7);

	// Distance terrain-luminance harmonization: smoothly melt far LOD1/LOD2 grass color & sheen
	// into the underlying terrain color BEFORE fading out -> eliminates any bright circle edge!
	vec3 horizon_ground = ground_col * vec3(1.06, 1.08, 0.98);
	final_col = mix(final_col, mix(horizon_ground, final_col, 0.35), v_color_blend);

	ALBEDO = final_col;
	ROUGHNESS = mix(mix(max(base_roughness, 0.72), max(tip_roughness, 0.68), h_t), 0.92, v_color_blend);
	SPECULAR = specular_amount * 0.35 * (1.0 - v_color_blend * 0.75);
	METALLIC = 0.0;

	// Warm backlit translucency concentrated toward near tips & petals (capped to prevent white sun-glare blowout!)
	float tip_glow = pow(h_t, backlight_power);
	float petal_boost = mix(1.0, 1.35, is_petal);
	float dist_bl_atten = 1.0 - v_color_blend * 0.78;
	BACKLIGHT = min(final_col * backlight_tint * (backlight_strength * 0.52) * tip_glow * petal_boost * dist_bl_atten, vec3(0.42));
}
