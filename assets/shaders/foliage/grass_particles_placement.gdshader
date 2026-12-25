shader_type particles;

// Multi-Tier Frustum-Culled Concentric Clipmap GPU Grass, Clover & Wildflower Placement (Godot 4.3 Forward+)
// Eliminates vertex-collapse waste and off-screen overdraw:
// - Dedicated layer_mode (0=LOD0 Grass, 1=LOD0 Clover, 2=LOD0 Flowers, 3=LOD1 Mid Grass, 4=LOD2 Far Meadow)
//   so each tier renders ONLY its lean purpose-built LOD mesh with ZERO wasted collapsed triangles
// - Frustum-forward-shifted world-snapped grid center puts ~75% of instances in front of the camera
//   while keeping blades 100% world-locked (zero swimming during high-speed dragon flight)
// - Camera-frustum cone culling collapses off-screen particles before height/noise sampling
// - Annulus min/max distance bounds prevent outer LODs from double-drawing over inner LODs
// - Shares exact botanical patch noise coordinates with the terrain splatmap shader for seamless horizon blending

group_uniforms grid_and_ring;
uniform int layer_mode = 0; // 0=LOD0 Grass, 1=LOD0 Clover, 2=LOD0 Flowers, 3=LOD1 Mid, 4=LOD2 Far
uniform vec3 camera_pos = vec3(0.0, 2.0, 0.0);
uniform vec3 camera_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 grid_center_xz = vec2(0.0, 0.0);
uniform float frustum_cos_limit = 0.14;
uniform float near_uncull_radius = 10.0;
uniform float camera_agl = 2.0;
uniform float altitude_cutoff_agl = 80.0;
uniform float min_ring_distance = 0.0;
uniform float max_ring_distance = 34.0;
uniform int grid_rows = 30;
uniform float grid_spacing = 1.55;
uniform int clumps_per_cell = 3;
uniform int blades_per_clump = 3;
uniform float clump_radius = 0.78;
uniform float wildflower_chance = 0.16;
uniform float clover_patch_density = 0.62;
uniform float root_sink_offset = 0.025;

group_uniforms terrain_maps;
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform bool use_height_map = true;
uniform bool use_biome_map = true;
// world_bounds = vec4(min_x, min_z, 1.0 / size_x, 1.0 / size_z)
uniform vec4 world_bounds = vec4(-162.0, -162.0, 0.00308642, 0.00308642);
uniform float height_scale_mult = 1.0;
uniform float height_offset = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

vec3 sample_flower_cohort_color(float species_n, float tint_roll) {
	if (species_n < 0.34) {
		// Sunny meadow daisies (creamy white petals + golden center)
		return mix(vec3(0.97, 0.95, 0.88), vec3(0.98, 0.90, 0.62), step(0.82, tint_roll));
	} else if (species_n < 0.64) {
		// Golden buttercup drift with scattered daisies
		return mix(vec3(0.98, 0.80, 0.14), vec3(0.97, 0.95, 0.86), step(0.76, tint_roll));
	} else if (species_n < 0.83) {
		// Soft Flanders meadow cornflower / wild violet-blue & cream drift
		return mix(vec3(0.46, 0.56, 0.94), vec3(0.96, 0.94, 0.88), step(0.66, tint_roll));
	} else {
		// Scarlet Flanders poppies & warm buttercups
		return mix(vec3(0.90, 0.18, 0.12), vec3(0.97, 0.82, 0.18), step(0.70, tint_roll));
	}
}

void start() {
	ACTIVE = true;
	TRANSFORM = mat4(0.0);
	COLOR = vec4(1.0);
	CUSTOM = vec4(1.0, 1.0, 0.0, 0.0);
}

void process() {
	bool visible_inst = (camera_agl < altitude_cutoff_agl);
	mat4 out_xform = mat4(0.0);
	vec4 out_color = vec4(1.0);
	vec4 out_custom = vec4(1.0, 1.0, 0.0, 0.0);

	if (visible_inst) {
		int idx = int(INDEX);
		int cpc = max(clumps_per_cell, 1);
		int bpc = max(blades_per_clump, 1);
		int slots_per_cell = cpc * bpc;
		int rows = max(grid_rows, 1);

		int cell_linear = idx / slots_per_cell;
		int local_slot = idx - cell_linear * slots_per_cell;
		int clump_id = local_slot / bpc;
		int blade_id = local_slot - clump_id * bpc;

		int cell_z_i = cell_linear / rows;
		int cell_x_i = cell_linear - cell_z_i * rows;

		// World-space integer grid snap around frustum-shifted center -> zero swimming during turns/flight!
		vec2 cell_idx_world = floor(grid_center_xz / grid_spacing) + vec2(float(cell_x_i - rows / 2), float(cell_z_i - rows / 2));
		vec2 cell_origin_xz = cell_idx_world * grid_spacing;

		// Quick XZ annulus & camera-frustum cone pre-cull BEFORE texture/noise lookups!
		vec2 cell_mid_xz = cell_origin_xz + vec2(grid_spacing * 0.5);
		vec2 to_cell_xz = cell_mid_xz - camera_pos.xz;
		float cell_dist_xz = length(to_cell_xz);
		float pad = grid_spacing * 1.45;
		bool in_annulus_xz = (cell_dist_xz <= max_ring_distance + pad) && (cell_dist_xz >= max(0.0, min_ring_distance - pad));
		bool in_cone = true;
		if (cell_dist_xz > near_uncull_radius) {
			vec2 fwd_xz = normalize(camera_forward.xz + vec2(0.0001, 0.0));
			float cos_ang = dot(to_cell_xz / max(cell_dist_xz, 0.001), fwd_xz);
			in_cone = (cos_ang >= frustum_cos_limit);
		}

		if (in_annulus_xz && in_cone) {
			// Deterministic cell clumping keyed to world cell coords + layer offset so layers interleave naturally
			float layer_salt = float(layer_mode) * 17.37;
			vec2 clump_seed = cell_idx_world * 1.73 + vec2(float(clump_id) * 19.31 + layer_salt, float(clump_id) * 7.17 - layer_salt);
			vec2 clump_jitter = hash22(clump_seed);
			vec2 clump_center_xz = cell_origin_xz + (0.08 + clump_jitter * 0.84) * grid_spacing;

			vec2 blade_seed = clump_seed + vec2(float(blade_id) * 13.7, float(blade_id) * 29.1);
			vec2 b_rand = hash22(blade_seed);
			float ang = b_rand.x * 6.2831853;
			float rad = sqrt(b_rand.y) * clump_radius;
			vec2 world_xz = clump_center_xz + vec2(cos(ang), sin(ang)) * rad;

			vec2 uv = (world_xz - world_bounds.xy) * world_bounds.zw;
			bool in_bounds = (uv.x > 0.002 && uv.x < 0.998 && uv.y > 0.002 && uv.y < 0.998);

			if (in_bounds) {
				vec4 bio = use_biome_map ? textureLod(biome_map, uv, 0.0) : vec4(1.0, 0.55, 0.55, 0.5);
				float dens_roll = hash12(blade_seed + vec2(41.2, 17.8));

				if (bio.r >= 0.06 && dens_roll <= clamp(bio.r * 1.25, 0.0, 1.0)) {
					float gy = height_offset;
					if (use_height_map) {
						gy = textureLod(height_map, uv, 0.0).r * height_scale_mult + height_offset;
					}
					vec3 world_pos = vec3(world_xz.x, gy - root_sink_offset, world_xz.y);
					float dist_3d = distance(camera_pos, world_pos);

					if (dist_3d >= min_ring_distance && dist_3d <= max_ring_distance) {
						float v_roll = hash12(blade_seed + vec2(73.1, 5.4));
						float tint_roll = hash12(blade_seed + vec2(11.9, 88.3));
						float phase = hash12(blade_seed + vec2(92.4, 31.7));
						bool emit = true;
						float h_scale = 1.0;
						float w_scale = 1.0;
						vec3 inst_col = vec3(0.40, 0.54, 0.20);

						if (layer_mode == 0) {
							// LOD0 Grass: lush 4-blade meadow tufts, taller waves in open pastures
							float tall_n = vnoise(world_xz * 0.072 + vec2(-5.5, -14.2));
							float is_tall = step(0.54, tall_n) * step(0.38, bio.g);
							float gv = mix(0.86, 1.18, tint_roll);
							float warm = mix(0.92, 1.12, bio.a);
							inst_col = mix(
								vec3(gv * 0.36 * warm, gv * 0.52, gv * 0.18),
								vec3(gv * 0.48, gv * 0.58, gv * 0.22),
								is_tall
							);
							h_scale = mix(0.92, 1.44, hash12(blade_seed + vec2(3.1, 14.2))) * mix(1.0, 1.38, is_tall);
							w_scale = mix(0.96, 1.42, hash12(blade_seed + vec2(27.5, 6.8)));
						} else if (layer_mode == 1) {
							// LOD0 Clover Carpet: ONLY spawns inside coherent 6-14m clover beds!
							float clover_n = vnoise(world_xz * 0.088 + vec2(4.2, 11.7));
							float clover_w = smoothstep(0.46, 0.72, clover_n) * clover_patch_density;
							emit = (v_roll < clover_w);
							inst_col = (tint_roll < 0.70) ? vec3(0.96, 0.95, 0.88) : vec3(0.92, 0.62, 0.72);
							h_scale = mix(0.88, 1.28, tint_roll);
							w_scale = mix(1.04, 1.45, phase);
						} else if (layer_mode == 2) {
							// LOD0 Wildflower Bouquets: ONLY spawns in sweeping wildflower drifts + stray blooms!
							float flower_n = vnoise(world_xz * 0.078 + vec2(19.4, -7.3));
							float flower_w = smoothstep(0.50, 0.76, flower_n) * mix(0.70, 1.50, bio.a);
							float flower_prob = max(flower_w * 0.82, wildflower_chance * 0.16);
							emit = (bio.g > 0.22 && v_roll < flower_prob);
							if (emit) {
								float species_n = vnoise(world_xz * 0.052 + vec2(-12.1, 8.6));
								inst_col = sample_flower_cohort_color(species_n, tint_roll);
								h_scale = mix(0.88, 1.34, tint_roll);
								w_scale = mix(0.94, 1.30, phase);
							}
						} else if (layer_mode == 3) {
							// LOD1 Mid-Range Widened Grass (20..88m) + subtle wildflower drift color continuity!
							float gv = mix(0.88, 1.15, tint_roll);
							float warm = mix(0.94, 1.10, bio.a);
							inst_col = vec3(gv * 0.39 * warm, gv * 0.53, gv * 0.20);
							// Carry wildflower drift color impressions smoothly across LOD1 at ZERO extra flower mesh cost!
							float flower_n = vnoise(world_xz * 0.078 + vec2(19.4, -7.3));
							float flower_w = smoothstep(0.54, 0.78, flower_n) * mix(0.70, 1.40, bio.a);
							if (bio.g > 0.24 && v_roll < flower_w * 0.36) {
								float species_n = vnoise(world_xz * 0.052 + vec2(-12.1, 8.6));
								vec3 fcol = sample_flower_cohort_color(species_n, tint_roll);
								inst_col = mix(inst_col, fcol, 0.62);
							}
							h_scale = mix(0.95, 1.48, hash12(blade_seed + vec2(3.1, 14.2)));
							w_scale = mix(1.05, 1.50, hash12(blade_seed + vec2(27.5, 6.8)));
						} else {
							// LOD2 Far Horizon Meadow (64..175m) -> terrain-matched sunlit fuzz + faint drift pools
							float gv = mix(0.90, 1.12, tint_roll);
							inst_col = vec3(gv * 0.38, gv * 0.50, gv * 0.20);
							float flower_n = vnoise(world_xz * 0.078 + vec2(19.4, -7.3));
							float flower_w = smoothstep(0.58, 0.80, flower_n) * mix(0.65, 1.30, bio.a);
							if (bio.g > 0.28 && v_roll < flower_w * 0.26) {
								float species_n = vnoise(world_xz * 0.052 + vec2(-12.1, 8.6));
								vec3 fcol = sample_flower_cohort_color(species_n, tint_roll);
								inst_col = mix(inst_col, fcol, 0.38);
							}
							h_scale = mix(0.95, 1.40, hash12(blade_seed + vec2(3.1, 14.2)));
							w_scale = mix(1.10, 1.55, hash12(blade_seed + vec2(27.5, 6.8)));
						}

						if (emit) {
							float yaw = hash12(blade_seed + vec2(51.3, 19.2)) * 6.2831853;
							float cy = cos(yaw);
							float sy = sin(yaw);

							out_xform = mat4(
								vec4(cy, 0.0, -sy, 0.0),
								vec4(0.0, 1.0, 0.0, 0.0),
								vec4(sy, 0.0, cy, 0.0),
								vec4(world_pos, 1.0)
							);
							out_color = vec4(inst_col, 1.0);
							out_custom = vec4(h_scale, w_scale, phase, float(layer_mode));
						}
					}
				}
			}
		}
	}

	TRANSFORM = out_xform;
	COLOR = out_color;
	CUSTOM = out_custom;
}
