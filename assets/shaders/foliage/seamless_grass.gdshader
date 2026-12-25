shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// Seamless Grass & Wildflower Shader (Godot 4.3 Forward+)
// Inspired by @memoryfloater's foliage pipeline:
// - Single-draw-call multi-variant rendering via INSTANCE_CUSTOM + merged-mesh vertex collapse
// - Terrain-aligned custom normals + curved blade cross-section specular highlight
// - Even front/backface lighting by writing view-space NORMAL in fragment()
// - Warm tip-weighted BACKLIGHT translucency
// - World-XZ terrain albedo blending + root AO grounding
// - Scrolling world-space FBM wind + optional high-frequency UV flutter + actor parting
// - Smooth distance terrain sink (plus optional ALPHA_HASH_SCALE dithering past ~100m)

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
uniform vec3 tip_tint : source_color = vec3(1.18, 1.24, 0.78);
uniform float biome_tip_mix : hint_range(0.0, 1.0) = 0.55;
uniform float root_ao_darkness : hint_range(0.1, 1.0) = 0.52;
uniform float curve_normal_strength : hint_range(0.0, 1.0) = 0.32;
uniform float base_roughness : hint_range(0.2, 1.0) = 0.84;
uniform float tip_roughness : hint_range(0.1, 1.0) = 0.48;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.32;

group_uniforms translucency;
uniform float backlight_strength : hint_range(0.0, 2.0) = 0.58;
uniform vec3 backlight_tint : source_color = vec3(0.95, 1.0, 0.42);
uniform float backlight_power : hint_range(0.5, 4.0) = 1.5;

group_uniforms wind_and_flutter;
uniform vec2 wind_direction = vec2(0.84, 0.54);
uniform float wind_speed = 1.35;
uniform float wind_strength = 0.18;
uniform float wind_noise_scale = 0.065;
uniform bool enable_uv_flutter = true;
uniform float flutter_speed = 6.8;
uniform float flutter_strength = 0.028;

group_uniforms distance_fade;
uniform float fade_start = 76.0;
uniform float fade_end = 102.0;
uniform float sink_depth = 0.38;
uniform float camera_agl = 0.0;
uniform float altitude_cutoff_agl = 80.0;
uniform bool use_alpha_hash_fade = false;
uniform float alpha_hash_scale : hint_range(0.1, 4.0) = 1.0;
uniform bool use_variant_collapse = true;

group_uniforms actor_interaction;
uniform vec3 u_player_pos = vec3(0.0, -100.0, 0.0);
uniform vec3 u_dragon_pos = vec3(0.0, -100.0, 0.0);
uniform float u_dragon_radius = 2.4;

varying vec3 v_world_normal;
varying vec2 v_terrain_uv;
varying vec3 v_inst_color;
varying float v_surface_mask;
varying float v_is_clover;
varying float v_fade_t;
varying float v_biome_lush;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.17 + vec2(13.1, 7.7)) * 0.35;
}

void vertex() {
	// Single-draw-call variant selection via merged mesh vertex collapse:
	// UV2.x encodes the sub-mesh variant ID; INSTANCE_CUSTOM.a carries the active variant ID.
	if (use_variant_collapse && abs(round(UV2.x) - round(INSTANCE_CUSTOM.a)) > 0.25) {
		VERTEX = vec3(0.0);
		v_world_normal = vec3(0.0, 1.0, 0.0);
		v_terrain_uv = vec2(0.5);
		v_inst_color = vec3(1.0);
		v_surface_mask = 0.0;
		v_is_clover = 0.0;
		v_fade_t = 1.0;
		v_biome_lush = 0.5;
	} else {
		// Exact world position of this instance base (incorporates chunk NODE_POSITION_WORLD)
		vec3 inst_world_base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec2 chunk_ref_xz = NODE_POSITION_WORLD.xz;
		vec2 world_xz = mix(inst_world_base.xz, chunk_ref_xz, 0.0);
		vec2 t_uv = clamp((world_xz - world_bounds.xy) * world_bounds.zw, vec2(0.001), vec2(0.999));
		v_terrain_uv = t_uv;

		// Unpack INSTANCE_CUSTOM: r = height scale, g = width scale, b = random phase, a = variant ID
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

		// Full 3D Euclidean distance + vertical AGL climb sink/melt (zero pop-in during takeoff/dive!)
		vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		float dist_3d = distance(cam_pos, inst_world_base);
		float dist_fade = smoothstep(fade_start, fade_end, dist_3d);
		float agl_fade = smoothstep(altitude_cutoff_agl * 0.65, altitude_cutoff_agl, camera_agl);
		float fade_t = max(dist_fade, agl_fade);
		v_fade_t = fade_t;

		if (!use_alpha_hash_fade) {
			local_v.y = local_v.y * (1.0 - fade_t * 0.65) - fade_t * sink_depth;
			if (fade_t >= 0.995) {
				local_v = vec3(0.0);
			}
		}

		// Scrolling world-space FBM wind weighted by blade height (UV.y)
		float h_weight = pow(clamp(UV.y, 0.0, 1.0), 1.45);
		vec2 w_dir = normalize(wind_direction + vec2(0.0001));
		vec2 wind_uv = inst_world_base.xz * wind_noise_scale - w_dir * (TIME * wind_speed);
		float gust = fbm2(wind_uv) * 2.0 - 0.65; // Asymmetric gusts lean predominantly downwind
		float micro_gust = sin(TIME * (wind_speed * 2.4) + rand_phase * 6.2831 + inst_world_base.x * 0.75 + inst_world_base.z * 0.62);

		vec2 world_disp = (w_dir * gust + vec2(-w_dir.y, w_dir.x) * micro_gust * 0.22) * wind_strength * h_weight;

		// Optional high-frequency sine-wave UV flutter for flower petals & dense tips
		v_surface_mask = UV2.y;
		v_is_clover = (use_variant_collapse && abs(round(UV2.x) - 2.0) < 0.25) ? 1.0 : 0.0;
		if (enable_uv_flutter) {
			float petal_f = step(0.45, v_surface_mask);
			float flutter_w = mix(h_weight * 0.45, 1.0, petal_f);
			float fl = sin(TIME * flutter_speed + rand_phase * 12.566 + UV.x * 3.14159 + inst_world_base.x * 2.1);
			world_disp += vec2(-w_dir.y, w_dir.x) * fl * flutter_strength * flutter_w;
			local_v.y += cos(TIME * flutter_speed * 0.85 + rand_phase * 9.42) * flutter_strength * 0.35 * flutter_w;
		}

		// Real-time player & dragon grass parting (zero CPU overhead)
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

		// Apply world-space horizontal wind/parting displacement cleanly in local blade space
		mat3 inv_basis = inverse(mat3(MODEL_MATRIX));
		vec3 local_disp = inv_basis * vec3(world_disp.x, 0.0, world_disp.y);
		local_v += local_disp;
		// Subtle arc dip as blade bends sideways so blades don't stretch unnaturally
		local_v.y -= min(dot(world_disp, world_disp) * 0.35, local_v.y * 0.35);

		VERTEX = local_v;

		// Terrain-aligned custom normal + subtle curved cross-section across blade width (UV.x - 0.5)
		vec3 terrain_nrm = vec3(0.0, 1.0, 0.0);
		if (use_terrain_normal_map) {
			vec3 n_raw = textureLod(terrain_normal_map, t_uv, 0.0).rgb * 2.0 - 1.0;
			if (dot(n_raw, n_raw) > 0.01) {
				terrain_nrm = normalize(n_raw);
			}
		}
		// Mesh NORMAL stores each blade's local cross-width axis so multi-blade clumps curve accurately
		vec3 cross_axis_ws = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(0.0001, 0.0, 0.0));
		float curve_x = (UV.x - 0.5) * 2.0 * curve_normal_strength;
		// Tilt normal slightly with wind bend for soft rolling wind-wave highlights
		vec3 wind_tilt = vec3(world_disp.x, 0.0, world_disp.y) * 0.45;
		v_world_normal = normalize(terrain_nrm + cross_axis_ws * curve_x + wind_tilt);

		v_inst_color = COLOR.rgb;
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
	// For clover leaves & flower stems, avoid tinting green leaves with white/red petal colors!
	float is_foliage_leaf = 1.0 - step(0.35, v_surface_mask);
	vec3 leaf_tint_src = (v_is_clover > 0.5)
		? (ground_col * vec3(0.76, 1.18, 0.72)) // Rich emerald-clover leaf tone!
		: mix(ground_col * tip_tint, inst_lin * tip_tint, biome_tip_mix * is_foliage_leaf);
	// Slight golden-lush shift driven by biome map A channel
	leaf_tint_src *= mix(vec3(0.92, 0.96, 0.90), vec3(1.10, 1.06, 0.86), v_biome_lush);

	float h_t = clamp(UV.y, 0.0, 1.0);
	vec3 blade_col = mix(ground_col, leaf_tint_src, smoothstep(0.0, 1.0, h_t));

	// Distinguish 3 surface masks: 0.0 = grass/clover leaf, ~0.55 = pollen flower center, 1.0 = vibrant petals
	float is_center = smoothstep(0.35, 0.50, v_surface_mask) * (1.0 - smoothstep(0.65, 0.80, v_surface_mask));
	float is_petal = smoothstep(0.75, 0.92, v_surface_mask);
	// Red poppies get dark charcoal-velvet centers; daisies/buttercups/cornflowers get warm golden pollen!
	vec3 center_col = (inst_lin.r > 0.45 && inst_lin.g < 0.12)
		? vec3(0.05, 0.03, 0.02)
		: vec3(0.92, 0.58, 0.04);

	vec3 final_col = mix(blade_col, center_col, is_center);
	final_col = mix(final_col, inst_lin, is_petal);

	// Fake ambient occlusion at the root keeps blades firmly grounded
	float root_ao = mix(root_ao_darkness, 1.0, smoothstep(0.0, 0.62, h_t));
	final_col *= mix(root_ao, 1.0, max(is_petal, is_center) * 0.7);

	ALBEDO = final_col;
	ROUGHNESS = mix(base_roughness, tip_roughness, h_t);
	SPECULAR = specular_amount;
	METALLIC = 0.0;

	// Warm backlit translucency concentrated toward blade tips, clover leaves & flower petals
	float tip_glow = pow(h_t, backlight_power);
	float petal_boost = mix(1.0, 1.45, is_petal);
	BACKLIGHT = final_col * backlight_tint * backlight_strength * tip_glow * petal_boost;
}
