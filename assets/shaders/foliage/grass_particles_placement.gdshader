shader_type particles;

// Flight-Safe Camera-Following GPU Grass, Clover & Wildflower Ring (Godot 4.3 Forward+)
// Zero CPU streaming stutter & tiny VRAM footprint even during high-speed dragon flight:
// - Snaps a dense world-space grid around camera XZ every frame on the GPU
// - Places 3 organic clumps per grid cell (cell clumping)
// - Uses multi-scale world-space FBM patch noise to form natural sweeping clover beds
//   and coherent botanical wildflower drifts (daisies, buttercups, lavender, Flanders poppies)
// - Samples height_map & biome_map directly on the GPU
// - Packs (height_scale, width_scale, rand_phase, variant_id) into CUSTOM (INSTANCE_CUSTOM)
//   and tint into COLOR (INSTANCE_COLOR) for 1-draw-call rendering across all 4 lush variants
// - Automatically collapses instances above altitude_cutoff_agl (~80m AGL)

group_uniforms grid_and_ring;
uniform vec3 camera_pos = vec3(0.0, 2.0, 0.0);
uniform float camera_agl = 2.0;
uniform float altitude_cutoff_agl = 80.0;
uniform float max_ring_distance = 72.0;
uniform int grid_rows = 64;
uniform float grid_spacing = 1.55;
uniform int clumps_per_cell = 3;
uniform int blades_per_clump = 5;
uniform float clump_radius = 0.78;
uniform float wildflower_chance = 0.14;
uniform float clover_patch_density = 0.56;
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

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.13 + vec2(7.3, 13.1)) * 0.35;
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

		// Snap ring origin to world-space grid so grass never swims during high-speed flight
		vec2 cell_idx_world = floor(camera_pos.xz / grid_spacing) + vec2(float(cell_x_i - rows / 2), float(cell_z_i - rows / 2));
		vec2 cell_origin_xz = cell_idx_world * grid_spacing;

		// Deterministic 3-clump cell clumping keyed to world cell integer coords
		vec2 clump_seed = cell_idx_world * 1.73 + vec2(float(clump_id) * 19.31, float(clump_id) * 7.17);
		vec2 clump_jitter = hash22(clump_seed);
		vec2 clump_center_xz = cell_origin_xz + (0.08 + clump_jitter * 0.84) * grid_spacing;

		vec2 c_uv = (clump_center_xz - world_bounds.xy) * world_bounds.zw;
		bool in_bounds = (c_uv.x > 0.002 && c_uv.x < 0.998 && c_uv.y > 0.002 && c_uv.y < 0.998);

		if (in_bounds) {
			vec4 clump_bio = use_biome_map ? textureLod(biome_map, c_uv, 0.0) : vec4(1.0, 0.55, 0.55, 0.5);
			if (clump_bio.r >= 0.06) {
				// Scatter individual lush tuft/clover/bouquet inside its clump radius
				vec2 blade_seed = clump_seed + vec2(float(blade_id) * 13.7, float(blade_id) * 29.1);
				vec2 b_rand = hash22(blade_seed);
				float ang = b_rand.x * 6.2831853;
				float rad = sqrt(b_rand.y) * clump_radius * mix(0.80, 1.25, clump_bio.b);
				vec2 world_xz = clump_center_xz + vec2(cos(ang), sin(ang)) * rad;

				vec2 uv = (world_xz - world_bounds.xy) * world_bounds.zw;
				if (uv.x > 0.002 && uv.x < 0.998 && uv.y > 0.002 && uv.y < 0.998) {
					vec4 bio = use_biome_map ? textureLod(biome_map, uv, 0.0) : vec4(1.0, 0.55, 0.55, 0.5);
					// Keep carpet lush everywhere biome_map allows grass (only thin gently on sparse edges)
					float dens_roll = hash12(blade_seed + vec2(41.2, 17.8));
					if (bio.r >= 0.06 && dens_roll <= clamp(bio.r * 1.28, 0.0, 1.0)) {
						float gy = height_offset;
						if (use_height_map) {
							gy = textureLod(height_map, uv, 0.0).r * height_scale_mult + height_offset;
						}
						vec3 world_pos = vec3(world_xz.x, gy - root_sink_offset, world_xz.y);

						// Full 3D Euclidean distance cull
						if (distance(camera_pos, world_pos) <= max_ring_distance) {
							float v_roll = hash12(blade_seed + vec2(73.1, 5.4));
							float tint_roll = hash12(blade_seed + vec2(11.9, 88.3));
							float phase = hash12(blade_seed + vec2(92.4, 31.7));

							// Coherent botanical patch fields (6-14m wide clover beds & wildflower drifts!)
							float clover_n = fbm2(world_xz * 0.088 + vec2(4.2, 11.7));
							float flower_n = fbm2(world_xz * 0.078 + vec2(19.4, -7.3));
							float species_n = fbm2(world_xz * 0.052 + vec2(-12.1, 8.6));
							float tall_n = fbm2(world_xz * 0.068 + vec2(-5.5, -14.2));

							float clover_w = smoothstep(0.50, 0.74, clover_n) * clover_patch_density;
							float flower_w = smoothstep(0.54, 0.78, flower_n) * mix(0.65, 1.55, bio.a);

							float variant_id = 0.0; // Default: lush 6-blade meadow grass carpet fan
							float h_scale = mix(0.92, 1.42, hash12(blade_seed + vec2(3.1, 14.2)));
							float w_scale = mix(0.96, 1.45, hash12(blade_seed + vec2(27.5, 6.8)));
							vec3 inst_col;

							// Priority 1: Sweeping wildflower drifts (dense bouquets inside drift + rare stray blooms)
							float flower_prob = max(flower_w * 0.58, wildflower_chance * 0.16);
							if (bio.g > 0.24 && v_roll < flower_prob) {
								variant_id = 3.0; // Multi-stem wildflower bouquet w/ golden center
								// Coherent drift species cohorts so meadows have natural pools of color!
								if (species_n < 0.34) {
									// Sunny meadow daisies (creamy white petals + golden center)
									inst_col = mix(vec3(0.97, 0.95, 0.88), vec3(0.98, 0.90, 0.62), step(0.82, tint_roll));
								} else if (species_n < 0.64) {
									// Golden buttercup drift with scattered daisies
									inst_col = mix(vec3(0.98, 0.80, 0.14), vec3(0.97, 0.95, 0.86), step(0.76, tint_roll));
								} else if (species_n < 0.82) {
									// Soft Flanders meadow cornflower / wild violet-blue & cream drift
									inst_col = mix(vec3(0.46, 0.56, 0.94), vec3(0.96, 0.94, 0.88), step(0.68, tint_roll));
								} else {
									// Scarlet Flanders poppies & warm buttercups
									inst_col = mix(vec3(0.90, 0.18, 0.12), vec3(0.97, 0.82, 0.18), step(0.72, tint_roll));
								}
								h_scale = mix(0.88, 1.32, tint_roll);
								w_scale = mix(0.92, 1.28, phase);
							} else if (v_roll < flower_prob + clover_w * 0.72) {
								// Priority 2: Ground-hugging 3-leaf Clover Carpet Patch!
								variant_id = 2.0;
								// Clover blossom tint: mostly creamy white clover + soft blush-pink red clover
								inst_col = (tint_roll < 0.70) ? vec3(0.96, 0.95, 0.88) : vec3(0.92, 0.62, 0.72);
								h_scale = mix(0.88, 1.28, tint_roll);
								w_scale = mix(1.02, 1.42, phase);
							} else if (bio.g > 0.46 && (tall_n > 0.52 || clump_id == 1) && v_roll > 0.54) {
								// Priority 3: Tall arching 5-blade pasture grass / sedge waves
								variant_id = 1.0;
								float tv = mix(0.88, 1.18, tint_roll);
								inst_col = vec3(tv * 0.48, tv * 0.58, tv * 0.22);
								h_scale = mix(0.94, 1.38, tint_roll);
								w_scale = mix(0.96, 1.35, phase);
							} else {
								// Priority 4: Dense 6-blade meadow grass carpet fan
								variant_id = 0.0;
								float gv = mix(0.86, 1.18, tint_roll);
								float warm = mix(0.92, 1.12, bio.a);
								inst_col = vec3(gv * 0.36 * warm, gv * 0.52, gv * 0.18);
							}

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
							out_custom = vec4(h_scale, w_scale, phase, variant_id);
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
