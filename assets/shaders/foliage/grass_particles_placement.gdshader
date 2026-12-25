shader_type particles;

// Flight-Safe Camera-Following GPU Grass & Wildflower Ring (Godot 4.3 Forward+)
// Zero CPU streaming stutter & tiny VRAM footprint even during high-speed dragon flight:
// - Snaps a world-space grid around the active camera XZ every frame on the GPU
// - Places 3 distinct organic clumps per grid cell (cell clumping)
// - Samples baked/Terrain3D height_map & biome_map directly on the GPU
// - Packs (height_scale, width_scale, rand_phase, variant_id) into CUSTOM (INSTANCE_CUSTOM)
//   and biome/wildflower tint into COLOR (INSTANCE_COLOR) for 1-draw-call rendering
// - Automatically collapses instances above altitude_cutoff_agl (~80m AGL)

group_uniforms grid_and_ring;
uniform vec3 camera_pos = vec3(0.0, 2.0, 0.0);
uniform float camera_agl = 2.0;
uniform float altitude_cutoff_agl = 80.0;
uniform float max_ring_distance = 104.0;
uniform int grid_rows = 44;
uniform float grid_spacing = 4.6;
uniform int clumps_per_cell = 3;
uniform int blades_per_clump = 4;
uniform float clump_radius = 1.18;
uniform float wildflower_chance = 0.075;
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

void start() {
	ACTIVE = true;
	TRANSFORM = mat4(0.0);
	COLOR = vec4(1.0);
	CUSTOM = vec4(1.0, 1.0, 0.0, 0.0);
}

void process() {
	// Note: Godot 4 particle process() forbids early 'return', so we gate with a boolean.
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

		// Snap ring origin to world-space grid so grass never slides during high-speed flight
		vec2 cell_idx_world = floor(camera_pos.xz / grid_spacing) + vec2(float(cell_x_i - rows / 2), float(cell_z_i - rows / 2));
		vec2 cell_origin_xz = cell_idx_world * grid_spacing;

		// Deterministic 3-clump cell clumping keyed to world cell integer coords
		vec2 clump_seed = cell_idx_world * 1.73 + vec2(float(clump_id) * 19.31, float(clump_id) * 7.17);
		vec2 clump_jitter = hash22(clump_seed);
		vec2 clump_center_xz = cell_origin_xz + (0.14 + clump_jitter * 0.72) * grid_spacing;

		vec2 c_uv = (clump_center_xz - world_bounds.xy) * world_bounds.zw;
		bool in_bounds = (c_uv.x > 0.002 && c_uv.x < 0.998 && c_uv.y > 0.002 && c_uv.y < 0.998);

		if (in_bounds) {
			vec4 clump_bio = use_biome_map ? textureLod(biome_map, c_uv, 0.0) : vec4(1.0, 0.55, 0.55, 0.5);
			if (clump_bio.r >= 0.08) {
				// Scatter individual blade inside its clump radius
				vec2 blade_seed = clump_seed + vec2(float(blade_id) * 13.7, float(blade_id) * 29.1);
				vec2 b_rand = hash22(blade_seed);
				float ang = b_rand.x * 6.2831853;
				float rad = sqrt(b_rand.y) * clump_radius * mix(0.72, 1.28, clump_bio.b);
				vec2 world_xz = clump_center_xz + vec2(cos(ang), sin(ang)) * rad;

				vec2 uv = (world_xz - world_bounds.xy) * world_bounds.zw;
				if (uv.x > 0.002 && uv.x < 0.998 && uv.y > 0.002 && uv.y < 0.998) {
					vec4 bio = use_biome_map ? textureLod(biome_map, uv, 0.0) : vec4(1.0, 0.55, 0.55, 0.5);
					float dens_roll = hash12(blade_seed + vec2(41.2, 17.8));
					if (bio.r >= 0.08 && dens_roll <= bio.r) {
						// Sample exact terrain height directly on GPU
						float gy = height_offset;
						if (use_height_map) {
							gy = textureLod(height_map, uv, 0.0).r * height_scale_mult + height_offset;
						}
						vec3 world_pos = vec3(world_xz.x, gy - root_sink_offset, world_xz.y);

						// Full 3D Euclidean distance cull (retires smoothly during steep takeoff/dive)
						if (distance(camera_pos, world_pos) <= max_ring_distance) {
							float v_roll = hash12(blade_seed + vec2(73.1, 5.4));
							float tint_roll = hash12(blade_seed + vec2(11.9, 88.3));
							float phase = hash12(blade_seed + vec2(92.4, 31.7));

							float variant_id = 2.0; // Default: 3-blade meadow tuft
							float h_scale = mix(0.84, 1.28, hash12(blade_seed + vec2(3.1, 14.2)));
							float w_scale = mix(0.88, 1.32, hash12(blade_seed + vec2(27.5, 6.8)));
							vec3 inst_col;

							bool is_flower = (clump_id == 2 && blade_id == 0 && v_roll < wildflower_chance * mix(0.65, 1.75, bio.a) * 4.0)
								|| (v_roll < wildflower_chance * 0.45 * mix(0.5, 1.6, bio.a));

							if (is_flower && bio.g > 0.30) {
								variant_id = 3.0; // 3D Wildflower
								if (tint_roll < 0.20 && bio.a > 0.65) {
									inst_col = vec3(0.92, 0.22, 0.15); // Flanders poppy
								} else if (tint_roll < 0.62) {
									inst_col = vec3(0.97, 0.94, 0.84); // Meadow daisy
								} else {
									inst_col = vec3(0.96, 0.79, 0.20); // Buttercup
								}
								h_scale = mix(0.88, 1.28, tint_roll);
							} else if (bio.g > 0.56 && (clump_id == 1 || v_roll > 0.72)) {
								variant_id = 1.0; // Tall curved 7-vert pasture sedge
								float tv = mix(0.86, 1.14, tint_roll);
								inst_col = vec3(tv * 0.48, tv * 0.56, tv * 0.22);
								h_scale = mix(0.92, 1.36, tint_roll);
							} else {
								variant_id = (v_roll < 0.64) ? 2.0 : 0.0; // 3-blade tuft or narrow 5-vert blade
								float gv = mix(0.84, 1.15, tint_roll);
								float warm = mix(0.92, 1.10, bio.a);
								inst_col = vec3(gv * 0.36 * warm, gv * 0.49, gv * 0.19);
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
