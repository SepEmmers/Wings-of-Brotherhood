@tool
class_name ChunkedGrassSpawner3D
extends Node3D

## Spatially-chunked MultiMeshInstance3D Grass & Wildflower Spawner (@tool editor & runtime).
## Architecture:
## - Splits the world into fixed grid chunks (default 16x16m) centered at each chunk's true 3D
##   centroid for accurate native frustum culling and visibility_range fade-out.
## - Populates each sub-cell using 3-clump cell clumping modulated by a world-XZ biome map.
## - Packs (height_scale, width_scale, rand_phase, variant_id) into INSTANCE_CUSTOM and
##   biome/flower tint into INSTANCE_COLOR so grass blades, tall sedges, tufts, and wildflowers
##   render in a single draw call per chunk with zero alpha overdraw and zero per-frame CPU cost.

const SeamlessGrassShader := preload("res://assets/shaders/foliage/seamless_grass.gdshader")
const FoliageMeshLib := preload("res://scripts/foliage/FoliageMeshLibrary.gd")
const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")

@export_group("Grid & Clumping")
@export var world_bounds_min := Vector2(-96.0, -96.0)
@export var world_bounds_size := Vector2(192.0, 192.0)
@export_range(8.0, 64.0, 4.0) var chunk_size: float = 16.0
@export_range(1.5, 16.0, 0.25) var clump_cell_size: float = 2.8
@export_range(1, 6, 1) var clumps_per_cell: int = 3
@export_range(1, 32, 1) var instances_per_clump: int = 9
@export_range(0.25, 3.0, 0.05) var clump_radius: float = 0.92
@export_range(0.0, 0.45, 0.01) var wildflower_chance: float = 0.14
@export_range(0.0, 1.0, 0.02) var clover_patch_density: float = 0.56
@export var scatter_seed: int = 424299

@export_group("Lookup Maps & Material")
@export var biome_map: Texture2D = null
@export var terrain_albedo_map: Texture2D = null
@export var terrain_normal_map: Texture2D = null
@export var grass_mesh: Mesh = null
@export var grass_material: ShaderMaterial = null
@export_range(0.0, 0.2, 0.005) var root_sink_offset: float = 0.025

@export_group("Distance & Visibility")
@export var fade_start: float = 76.0
@export var fade_end: float = 102.0
@export var visibility_range_end: float = 110.0
@export var altitude_cutoff_agl: float = 80.0
@export var use_alpha_hash_fade: bool = false
@export var visibility_fade_mode: GeometryInstance3D.VisibilityRangeFadeMode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

@export_group("Editor Tooling")
@export var rebuild_now: bool = false:
	set(v):
		rebuild_now = false
		if v and is_inside_tree():
			rebuild_editor_chunks()

var _chunks_root: Node3D = null
var _active_material: ShaderMaterial = null
var _last_stats: Dictionary = {}
var _height_sampler_cb: Callable = Callable()


func get_stats() -> Dictionary:
	return _last_stats


func get_active_material() -> ShaderMaterial:
	return _active_material


func update_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float, downdraft: Dictionary = {}) -> void:
	if _active_material == null:
		return
	var d_rad := clampf(1.85 * dragon_scale, 1.8, 5.5)
	_active_material.set_shader_parameter("u_player_pos", player_pos)
	_active_material.set_shader_parameter("u_dragon_pos", dragon_pos)
	_active_material.set_shader_parameter("u_dragon_radius", d_rad)
	if not downdraft.is_empty():
		var orig: Vector3 = downdraft.get("origin", dragon_pos)
		_active_material.set_shader_parameter("u_downdraft_origin_radius", Vector4(orig.x, orig.y, orig.z, float(downdraft.get("max_radius", 14.0))))
		_active_material.set_shader_parameter("u_downdraft_wave", Vector4(
			float(downdraft.get("intensity", 0.0)),
			float(downdraft.get("ring_radius", 0.0)),
			float(downdraft.get("ring_width", 3.0)),
			float(downdraft.get("hover_wash", 0.0))
		))


func _process(_delta: float) -> void:
	if _chunks_root == null or _active_material == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	var gy := float(_height_sampler_cb.call(cam_pos.x, cam_pos.z)) if _height_sampler_cb.is_valid() else 0.0
	var agl := maxf(0.0, cam_pos.y - gy)
	var show := agl < altitude_cutoff_agl
	if _chunks_root.visible != show:
		_chunks_root.visible = show
	if show:
		_active_material.set_shader_parameter("camera_agl", agl)


## Editor convenience trigger: uses assigned maps (or a rolling-hills fallback sampler) to bake chunks.
func rebuild_editor_chunks() -> void:
	var sampler = TerrainSamplerScript.new()
	sampler.world_min = world_bounds_min
	sampler.world_size = world_bounds_size
	var maps := {}
	if biome_map != null or terrain_albedo_map != null or terrain_normal_map != null:
		maps = {
			"biome_map": biome_map,
			"albedo_map": terrain_albedo_map,
			"normal_map": terrain_normal_map,
			"biome_image": biome_map.get_image() if biome_map != null else null,
			"world_bounds": sampler.get_world_bounds_vec4(),
		}
	else:
		sampler = TerrainSamplerScript.create_rolling_hills_sampler(world_bounds_size.x * 0.5)
		maps = sampler.bake_terrain_maps(128)
	bake_from_sampler(sampler, Callable(), Callable(), maps)


## Populates and bakes all chunked MultiMeshInstance3D cells from a FoliageTerrainSampler.
## Zero per-frame CPU updates are needed after baking.
func bake_from_sampler(
	sampler,
	extra_exclude_cb: Callable = Callable(),
	poppy_zone_cb: Callable = Callable(),
	baked_maps: Dictionary = {},
	bake_resolution: int = 160
) -> Dictionary:
	_clear_chunks()

	_chunks_root = Node3D.new()
	_chunks_root.name = "GrassChunks"
	add_child(_chunks_root)
	_height_sampler_cb = sampler.height_cb

	var maps := baked_maps
	if maps.is_empty():
		maps = sampler.bake_terrain_maps(bake_resolution)
	var world_bounds: Vector4 = maps.get("world_bounds", sampler.get_world_bounds_vec4())
	var biome_img: Image = maps.get("biome_image", null)
	if biome_img == null and biome_map != null:
		biome_img = biome_map.get_image()

	var mat := _ensure_material(maps)
	var mesh_to_use: Mesh = grass_mesh if grass_mesh != null else FoliageMeshLib.get_merged_grass_flower_mesh()

	var min_x := world_bounds_min.x
	var min_z := world_bounds_min.y
	var max_x := min_x + world_bounds_size.x
	var max_z := min_z + world_bounds_size.y

	var chunks_x := maxi(1, int(ceil(world_bounds_size.x / maxf(chunk_size, 1.0))))
	var chunks_z := maxi(1, int(ceil(world_bounds_size.y / maxf(chunk_size, 1.0))))
	var total_chunks := chunks_x * chunks_z

	var cell_tfs: Array = []
	var cell_cols: Array = []
	var cell_custom: Array = []
	var cell_y_sum: PackedFloat32Array = PackedFloat32Array()
	cell_tfs.resize(total_chunks)
	cell_cols.resize(total_chunks)
	cell_custom.resize(total_chunks)
	cell_y_sum.resize(total_chunks)
	for i in range(total_chunks):
		cell_tfs[i] = []
		cell_cols[i] = []
		cell_custom[i] = []
		cell_y_sum[i] = 0.0

	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed

	var has_excl := extra_exclude_cb.is_valid()
	var has_poppy := poppy_zone_cb.is_valid()
	var step := maxf(clump_cell_size, 1.5)
	var sub_nx := maxi(1, int(floor(world_bounds_size.x / step)))
	var sub_nz := maxi(1, int(floor(world_bounds_size.y / step)))

	var total_grass := 0
	var total_sedge := 0
	var total_flowers := 0

	# Cell-clumped distribution: exactly `clumps_per_cell` (default 3) organic clumps per grid cell
	for sz in range(sub_nz):
		var cz0 := min_z + float(sz) * step
		for sx in range(sub_nx):
			var cx0 := min_x + float(sx) * step
			# Quick biome cell center check to skip wholly excluded cells (roads/water/buildings)
			var cell_center_b := TerrainSamplerScript.sample_image_world_xz(
				biome_img, world_bounds, cx0 + step * 0.5, cz0 + step * 0.5
			)
			# Still check corners if center is masked, unless completely barren
			for ci_clump in range(clumps_per_cell):
				var clump_x := cx0 + rng.randf_range(0.15, 0.85) * step
				var clump_z := cz0 + rng.randf_range(0.15, 0.85) * step
				if clump_x < min_x + 1.0 or clump_x > max_x - 1.0 or clump_z < min_z + 1.0 or clump_z > max_z - 1.0:
					continue

				var clump_bio := TerrainSamplerScript.sample_image_world_xz(biome_img, world_bounds, clump_x, clump_z)
				if clump_bio.r < 0.08:
					continue
				if has_excl and bool(extra_exclude_cb.call(clump_x, clump_z)):
					continue

				# Each of the 3 clumps in the cell picks a cohesive local flavor & height profile
				var clump_lush := clump_bio.a
				var clump_tall := (clump_bio.g > 0.56 and (ci_clump == 1 or rng.randf() < 0.32))
				var clump_flower_host := (ci_clump == 2 and rng.randf() < wildflower_chance * lerpf(0.65, 1.65, clump_lush) * 3.0)
				var clump_count := maxi(1, int(round(float(instances_per_clump) * lerpf(0.55, 1.25, clump_bio.r))))
				var local_rad := clump_radius * lerpf(0.75, 1.25, clump_bio.b)

				for bi in range(clump_count):
					var ang := rng.randf_range(0.0, TAU)
					var dist := sqrt(rng.randf()) * local_rad
					var x := clump_x + cos(ang) * dist
					var z := clump_z + sin(ang) * dist
					if x < min_x + 0.5 or x > max_x - 0.5 or z < min_z + 0.5 or z > max_z - 0.5:
						continue
					if has_excl and bool(extra_exclude_cb.call(x, z)):
						continue

					var bio := TerrainSamplerScript.sample_image_world_xz(biome_img, world_bounds, x, z)
					if bio.r < 0.08:
						continue

					var gy: float = sampler.sample_height(x, z) - root_sink_offset
					var chunk_ix := clampi(int(floor((x - min_x) / chunk_size)), 0, chunks_x - 1)
					var chunk_iz := clampi(int(floor((z - min_z) / chunk_size)), 0, chunks_z - 1)
					var chunk_idx := chunk_iz * chunks_x + chunk_ix

					var variant_id := FoliageMeshLib.VARIANT_BLADE_SHORT
					var inst_col: Color
					var h_scale := rng.randf_range(0.92, 1.40)
					var w_scale := rng.randf_range(0.96, 1.42)

					# Coherent organic botanical patches (matching GPU ring patch noise!)
					var clover_n := 0.5 + 0.5 * sin(x * 0.13 + 1.4) * cos(z * 0.12 - 0.8)
					var flower_n := 0.5 + 0.5 * sin(x * 0.11 - 2.1) * cos(z * 0.10 + 1.7)
					var species_n := 0.5 + 0.5 * sin(x * 0.065 + z * 0.055)
					var flower_prob := maxf(smoothstep(0.56, 0.84, flower_n) * 0.52 * lerpf(0.65, 1.5, bio.a), wildflower_chance * 0.16)
					var clover_prob := smoothstep(0.52, 0.80, clover_n) * clover_patch_density * 0.68
					var roll := rng.randf()

					if cell_center_b.g > 0.24 and roll < flower_prob:
						variant_id = FoliageMeshLib.VARIANT_WILDFLOWER
						var near_wheat := has_poppy and bool(poppy_zone_cb.call(x, z))
						if near_wheat and rng.randf() < 0.62:
							inst_col = Color(0.90, 0.18, 0.12) # Flanders poppy
						elif species_n < 0.36:
							inst_col = Color(0.97, 0.95, 0.88) # Meadow daisy drift
						elif species_n < 0.68:
							inst_col = Color(0.98, 0.80, 0.14) # Buttercup drift
						elif species_n < 0.86:
							inst_col = Color(0.46, 0.56, 0.94) # Wild cornflower / violet
						else:
							inst_col = Color(0.90, 0.18, 0.12) # Flanders poppy
						h_scale = rng.randf_range(0.88, 1.32)
						w_scale = rng.randf_range(0.92, 1.28)
						total_flowers += 1
					elif roll < flower_prob + clover_prob:
						variant_id = FoliageMeshLib.VARIANT_CLOVER_PATCH
						inst_col = Color(0.96, 0.95, 0.88) if rng.randf() < 0.70 else Color(0.92, 0.62, 0.72)
						h_scale = rng.randf_range(0.88, 1.26)
						w_scale = rng.randf_range(1.02, 1.40)
						total_grass += 1
					elif clump_tall and rng.randf() < 0.55:
						variant_id = FoliageMeshLib.VARIANT_BLADE_TALL
						var t_v := rng.randf_range(0.88, 1.18)
						inst_col = Color(t_v * 0.48, t_v * 0.58, t_v * 0.22)
						h_scale = rng.randf_range(0.94, 1.38)
						total_sedge += 1
					else:
						variant_id = FoliageMeshLib.VARIANT_BLADE_SHORT
						var g_v := rng.randf_range(0.86, 1.18)
						var warm := lerpf(0.92, 1.12, bio.a)
						inst_col = Color(g_v * 0.36 * warm, g_v * 0.52, g_v * 0.18)
						total_grass += 1

					var yaw := rng.randf_range(0.0, TAU)
					var lean_x := rng.randf_range(-0.10, 0.10)
					var lean_z := rng.randf_range(-0.10, 0.10)
					var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean_x) * Basis(Vector3.FORWARD, lean_z)
					var xf := Transform3D(b, Vector3(x, gy, z))

					(cell_tfs[chunk_idx] as Array).append(xf)
					(cell_cols[chunk_idx] as Array).append(inst_col)
					(cell_custom[chunk_idx] as Array).append(Color(h_scale, w_scale, rng.randf(), float(variant_id)))
					cell_y_sum[chunk_idx] += gy

	# Emit 1 MultiMeshInstance3D per populated grid chunk (single draw call for all 4 variants!)
	var chunk_batches := 0
	for iz in range(chunks_z):
		var c_center_z := min_z + (float(iz) + 0.5) * chunk_size
		for ix in range(chunks_x):
			var c_center_x := min_x + (float(ix) + 0.5) * chunk_size
			var idx := iz * chunks_x + ix
			var tfs: Array = cell_tfs[idx]
			if tfs.is_empty():
				continue
			var cols: Array = cell_cols[idx]
			var customs: Array = cell_custom[idx]
			var avg_y := cell_y_sum[idx] / float(tfs.size())
			var chunk_origin := Vector3(c_center_x, avg_y, c_center_z)

			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = mesh_to_use
			mm.instance_count = tfs.size()

			for k in range(tfs.size()):
				var world_xf: Transform3D = tfs[k]
				var local_xf := Transform3D(world_xf.basis, world_xf.origin - chunk_origin)
				mm.set_instance_transform(k, local_xf)
				mm.set_instance_color(k, cols[k])
				mm.set_instance_custom_data(k, customs[k])

			var mmi := MultiMeshInstance3D.new()
			mmi.name = "GrassChunk_%d_%d" % [ix, iz]
			mmi.position = chunk_origin
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = visibility_range_end
			mmi.visibility_range_fade_mode = visibility_fade_mode
			if visibility_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED:
				mmi.visibility_range_end_margin = maxf(fade_end - fade_start, 8.0)
			_chunks_root.add_child(mmi)
			chunk_batches += 1

	_last_stats = {
		"grass": total_grass,
		"sedge": total_sedge,
		"flowers": total_flowers,
		"total_instances": total_grass + total_sedge + total_flowers,
		"chunks": chunk_batches,
		"chunk_size_m": chunk_size,
	}
	return _last_stats


func _ensure_material(maps: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial
	if grass_material != null:
		mat = grass_material
	else:
		mat = ShaderMaterial.new()
		mat.shader = SeamlessGrassShader

	TerrainSamplerScript.apply_maps_to_material(mat, maps)
	mat.set_shader_parameter("fade_start", fade_start)
	mat.set_shader_parameter("fade_end", fade_end)
	mat.set_shader_parameter("altitude_cutoff_agl", altitude_cutoff_agl)
	mat.set_shader_parameter("use_alpha_hash_fade", use_alpha_hash_fade)
	mat.set_shader_parameter("use_variant_collapse", true)
	_active_material = mat
	return mat


func _clear_chunks() -> void:
	if _chunks_root != null and is_instance_valid(_chunks_root):
		_chunks_root.queue_free()
		_chunks_root = null
	var existing := get_node_or_null("GrassChunks")
	if existing != null:
		existing.queue_free()
