class_name Village3DFoliageSystem
extends RefCounted

## Spatially-chunked (16x16m grass/flower cells + 32x32m crop/reed/fern cells) seamless 3D foliage
## system for Godot 4.3 Forward+, inspired by @memoryfloater's devlogs.
## - Meadow grass, tall sedges, tufts, and wildflowers are scattered via ChunkedGrassSpawner3D
##   using 3-clump cell clumping, world-XZ biome/terrain-albedo/terrain-normal LUTs, and single-draw-call
##   multi-variant rendering via INSTANCE_CUSTOM + merged-mesh vertex collapse (zero alpha overdraw).
## - Golden wheat, canal reeds/cattails, and woodland ferns share seamless_grass.gdshader with
##   terrain-aligned normals, curved specular highlights, warm BACKLIGHT translucency, smooth distance
##   sink, and player/dragon grass parting.

const SeamlessGrassShader := preload("res://assets/shaders/foliage/seamless_grass.gdshader")
const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")
const FlightGrassRingScript := preload("res://scripts/foliage/FlightGrassRing3D.gd")
const ChunkedGrassSpawnerScript := preload("res://scripts/foliage/ChunkedGrassSpawner3D.gd")

const GRID_MIN := -148.0
const GRID_MAX := 148.0
const GRID_CELLS := 10

var _dressing_root: Node3D = null
var _grass_ring = null
var _grass_spawner = null
var _shared_mats: Array[ShaderMaterial] = []
var _mesh_wheat: ArrayMesh = null
var _mesh_reed: ArrayMesh = null
var _mesh_fern: ArrayMesh = null
var _terrain_maps: Dictionary = {}
var _chunk_build: Dictionary = {}

var _stats: Dictionary = {}


func get_stats() -> Dictionary:
	return _stats


func get_terrain_maps() -> Dictionary:
	return _terrain_maps


func clear_chunk_state() -> void:
	_chunk_build.clear()


func update_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float, downdraft: Dictionary = {}) -> void:
	if _grass_ring != null and is_instance_valid(_grass_ring):
		_grass_ring.update_actors(player_pos, dragon_pos, dragon_scale, downdraft)
	if _grass_spawner != null and is_instance_valid(_grass_spawner):
		_grass_spawner.update_actors(player_pos, dragon_pos, dragon_scale, downdraft)
	var d_rad := clampf(1.85 * dragon_scale, 1.8, 5.5)
	var dd_orig_r := Vector4(dragon_pos.x, dragon_pos.y, dragon_pos.z, 14.0)
	var dd_wave := Vector4(0.0, 0.0, 3.0, 0.0)
	if not downdraft.is_empty():
		var orig: Vector3 = downdraft.get("origin", dragon_pos)
		dd_orig_r = Vector4(orig.x, orig.y, orig.z, float(downdraft.get("max_radius", 14.0)))
		dd_wave = Vector4(
			float(downdraft.get("intensity", 0.0)),
			float(downdraft.get("ring_radius", 0.0)),
			float(downdraft.get("ring_width", 3.0)),
			float(downdraft.get("hover_wash", 0.0))
		)
	for smat in _shared_mats:
		if smat != null:
			smat.set_shader_parameter("u_player_pos", player_pos)
			smat.set_shader_parameter("u_dragon_pos", dragon_pos)
			smat.set_shader_parameter("u_dragon_radius", d_rad)
			smat.set_shader_parameter("u_downdraft_origin_radius", dd_orig_r)
			smat.set_shader_parameter("u_downdraft_wave", dd_wave)


func set_foliage_quality(preset: String) -> Dictionary:
	if _grass_ring != null and is_instance_valid(_grass_ring):
		var st: Dictionary = _grass_ring.set_quality_preset(preset)
		_stats["quality"] = st.get("quality", preset)
		_stats["max_triangles"] = st.get("max_triangles", 0)
		_stats["max_distance_m"] = st.get("max_distance_m", 175.0)
		return st
	return {}


func get_foliage_quality() -> String:
	if _grass_ring != null and is_instance_valid(_grass_ring):
		return _grass_ring.get_quality_preset()
	return "high"


func build(parent: Node3D, wb, config: Dictionary = {}) -> Dictionary:
	var data: Dictionary = config.get("data", {})
	var tree_positions: Array = config.get("tree_positions", [])
	return build_groundcover(parent, wb, data, tree_positions, config)


func build_groundcover(world_root: Node3D, layout_owner, data: Dictionary, tree_positions: Array = [], config: Dictionary = {}) -> Dictionary:
	begin_chunked_groundcover(world_root, layout_owner, data, tree_positions, config)
	while not step_chunked_build(999.0, true):
		pass
	return _stats


func begin_chunked_build(parent: Node3D, wb, config: Dictionary = {}) -> void:
	var data: Dictionary = config.get("data", {})
	var tree_positions: Array = config.get("tree_positions", [])
	begin_chunked_groundcover(parent, wb, data, tree_positions, config)


func begin_chunked_groundcover(world_root: Node3D, layout_owner, data: Dictionary, tree_positions: Array = [], config: Dictionary = {}) -> void:
	if _dressing_root != null and is_instance_valid(_dressing_root):
		_dressing_root.queue_free()
		_dressing_root = null
	_grass_ring = null
	_grass_spawner = null
	_chunk_build.clear()

	_dressing_root = Node3D.new()
	_dressing_root.name = "GroundDressing"
	world_root.add_child(_dressing_root)

	_ensure_meshes_and_materials()

	# Optional region-agnostic overrides (when empty, preserves exact Heverlee behavior)
	var half_ext := float(config.get("half_extent", 148.0))
	var grid_min := -half_ext
	var grid_max := half_ext
	var grid_cells := maxi(4, int(config.get("grid_cells", GRID_CELLS)))
	var waterline_y := float(config.get("waterline_y", -0.46))

	var exclude_cb: Callable = config.get("exclude_cb", Callable())
	var water_edge_cb: Callable = config.get("water_edge_cb", Callable())
	var water_surface_cb: Callable = config.get("water_surface_cb", Callable())
	var woodland_cb: Callable = config.get("woodland_cb", Callable())
	var custom_wheat_rects: Array = config.get("wheat_rects", [])
	var has_exclude_cb := exclude_cb.is_valid()
	var has_wheat_rects := config.has("wheat_rects")
	var has_water_edge_cb := water_edge_cb.is_valid()
	var has_water_surface_cb := water_surface_cb.is_valid()
	var has_woodland_cb := woodland_cb.is_valid()

	# Collect building/landmark exclusion boxes [cx, cz, half_x, half_z]
	var excl_boxes := [] if has_exclude_cb else _collect_building_exclusions(data)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.get("seed", 424299))

	var cell_size := (grid_max - grid_min) / float(grid_cells)
	var num_cells := grid_cells * grid_cells

	# 1. Unified Terrain Height/Normal/Albedo/Biome LUTs + 16x16m 3-Clump Grass & Wildflower Spawner
	var grass_excl_cb: Callable
	var poppy_zone_cb: Callable
	var crop_gold_cb: Callable

	if has_exclude_cb:
		grass_excl_cb = func(x: float, z: float) -> bool:
			if bool(exclude_cb.call(x, z)):
				return true
			if has_wheat_rects and _custom_wheat_sdf(x, z, custom_wheat_rects) < 0.45:
				return true
			var gy := _sample_y(layout_owner, x, z) - 0.025
			return gy < waterline_y + 0.02
		if has_wheat_rects:
			crop_gold_cb = func(x: float, z: float) -> float:
				return _custom_wheat_sdf(x, z, custom_wheat_rects)
			poppy_zone_cb = func(x: float, z: float) -> bool:
				return _custom_wheat_sdf(x, z, custom_wheat_rects) < 5.5
	else:
		grass_excl_cb = func(x: float, z: float) -> bool:
			if x > 11.4 and x < 20.6:
				return true
			if _is_inside_excl_box(x, z, excl_boxes):
				return true
			if _is_on_cobble_or_road(x, z):
				return true
			var d_gold := _crop_gold_sdf(x, z)
			var d_loam := _sd_round_box(Vector2(x, z) - Vector2(-114.0, 52.0), Vector2(14.5, 10.5), 2.0)
			return d_gold < 0.45 or d_loam < 0.45
		crop_gold_cb = func(x: float, z: float) -> float:
			return _crop_gold_sdf(x, z)
		poppy_zone_cb = func(x: float, z: float) -> bool:
			return _crop_gold_sdf(x, z) < 5.5

	var sampler = TerrainSamplerScript.create_village_sampler(
		layout_owner,
		maxf(half_ext + 14.0, 162.0),
		grass_excl_cb,
		crop_gold_cb
	)
	sampler.begin_bake_terrain_maps(int(config.get("lut_resolution", 160)))

	_chunk_build = {
		"stage": "bake_lut",
		"layout_owner": layout_owner,
		"tree_positions": tree_positions,
		"config": config,
		"sampler": sampler,
		"rng": rng,
		"grid_min": grid_min,
		"grid_max": grid_max,
		"grid_cells": grid_cells,
		"cell_size": cell_size,
		"waterline_y": waterline_y,
		"exclude_cb": exclude_cb,
		"water_edge_cb": water_edge_cb,
		"water_surface_cb": water_surface_cb,
		"woodland_cb": woodland_cb,
		"custom_wheat_rects": custom_wheat_rects,
		"has_exclude_cb": has_exclude_cb,
		"has_wheat_rects": has_wheat_rects,
		"has_water_edge_cb": has_water_edge_cb,
		"has_water_surface_cb": has_water_surface_cb,
		"has_woodland_cb": has_woodland_cb,
		"excl_boxes": excl_boxes,
		"grass_excl_cb": grass_excl_cb,
		"poppy_zone_cb": poppy_zone_cb,
		"wheat_tfs": _alloc_cell_arrays(num_cells),
		"wheat_cols": _alloc_cell_arrays(num_cells),
		"fern_tfs": _alloc_cell_arrays(num_cells),
		"fern_cols": _alloc_cell_arrays(num_cells),
		"reed_tfs": _alloc_cell_arrays(num_cells),
		"reed_cols": _alloc_cell_arrays(num_cells),
		"cnt_grass": 0,
		"cnt_sedge": 0,
		"cnt_flower": 0,
		"cnt_wheat": 0,
		"cnt_reed": 0,
		"cnt_fern": 0,
		"grass_stats": {},
	}


func step_chunked_build(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _chunk_build.is_empty():
		return true
	var stage: String = str(_chunk_build.get("stage", "done"))
	if stage == "done":
		return true

	while stage != "done":
		var st := _chunk_build
		var config: Dictionary = st["config"]
		var layout_owner = st["layout_owner"]
		var sampler = st["sampler"]
		var rng: RandomNumberGenerator = st["rng"]
		var grid_min: float = float(st["grid_min"])
		var grid_max: float = float(st["grid_max"])
		var grid_cells: int = int(st["grid_cells"])
		var cell_size: float = float(st["cell_size"])
		var waterline_y: float = float(st["waterline_y"])
		var exclude_cb: Callable = st["exclude_cb"]
		var water_edge_cb: Callable = st["water_edge_cb"]
		var water_surface_cb: Callable = st["water_surface_cb"]
		var woodland_cb: Callable = st["woodland_cb"]
		var custom_wheat_rects: Array = st["custom_wheat_rects"]
		var has_exclude_cb: bool = bool(st["has_exclude_cb"])
		var has_wheat_rects: bool = bool(st["has_wheat_rects"])
		var has_water_edge_cb: bool = bool(st["has_water_edge_cb"])
		var has_water_surface_cb: bool = bool(st["has_water_surface_cb"])
		var has_woodland_cb: bool = bool(st["has_woodland_cb"])
		var excl_boxes: Array = st["excl_boxes"]

		match stage:
			"bake_lut":
				var lut_done: bool = sampler.step_bake_terrain_maps(budget_ms, sync_flush)
				if not lut_done:
					return false
				_terrain_maps = sampler.finish_bake_terrain_maps()
				if _dressing_root != null and is_instance_valid(_dressing_root) and _dressing_root.is_inside_tree() and _terrain_maps.has("world_bounds"):
					var w_off: Vector3 = _dressing_root.global_position
					if w_off.length_squared() > 0.0001:
						var wb: Vector4 = _terrain_maps["world_bounds"]
						_terrain_maps["world_bounds"] = Vector4(wb.x + w_off.x, wb.y + w_off.z, wb.z, wb.w)
				for smat in _shared_mats:
					TerrainSamplerScript.apply_maps_to_material(smat, _terrain_maps)
				st["stage"] = "grass_and_ao"
				stage = "grass_and_ao"
				if not sync_flush:
					return false
			"grass_and_ao":
				var tree_positions: Array = st["tree_positions"]
				if not tree_positions.is_empty():
					var wb_target = null
					if layout_owner != null:
						if layout_owner.has_method("apply_macro_canopy_ao"):
							wb_target = layout_owner
						elif "world_builder" in layout_owner and layout_owner.world_builder != null and layout_owner.world_builder.has_method("apply_macro_canopy_ao"):
							wb_target = layout_owner.world_builder
					if wb_target != null:
						wb_target.apply_macro_canopy_ao(tree_positions, sampler.world_min, sampler.world_size)

				var has_forward_rd := (RenderingServer.get_rendering_device() != null and DisplayServer.get_name() != "headless")
				var use_gpu_ring := bool(config.get("use_gpu_grass_ring", has_forward_rd))
				var cnt_grass := 0
				var cnt_sedge := 0
				var cnt_flower := 0
				var grass_stats: Dictionary = {}

				if use_gpu_ring:
					_grass_ring = FlightGrassRingScript.new()
					_grass_ring.name = "FlightGrassRing3D"
					var saved_q := str(GameState.foliage_quality) if GameState != null else "high"
					_grass_ring.quality_preset = str(config.get("foliage_quality", saved_q))
					_grass_ring.grid_rows = int(config.get("gpu_grid_rows", 30))
					_grass_ring.grid_spacing = float(config.get("gpu_grid_spacing", 1.50))
					_grass_ring.clumps_per_cell = int(config.get("clumps_per_cell", 3))
					_grass_ring.blades_per_clump = int(config.get("gpu_blades_per_clump", 3))
					_grass_ring.clump_radius = float(config.get("clump_radius", 0.78))
					_grass_ring.wildflower_chance = float(config.get("wildflower_chance", 0.16))
					_grass_ring.clover_patch_density = float(config.get("clover_patch_density", 0.62))
					_grass_ring.max_ring_distance = float(config.get("max_ring_distance", 175.0))
					_grass_ring.fade_start = 132.0
					_grass_ring.fade_end = 175.0
					_grass_ring.altitude_cutoff_agl = float(config.get("altitude_cutoff_agl", 95.0))
					grass_stats = _grass_ring.configure_from_maps(_terrain_maps, sampler.height_cb)
					_dressing_root.add_child(_grass_ring)
					cnt_grass = int(grass_stats.get("gpu_particles", 0))
					grass_stats["chunks"] = int(grass_stats.get("draw_calls", 5))
				else:
					_grass_spawner = ChunkedGrassSpawnerScript.new()
					_grass_spawner.name = "SeamlessGrassSpawner"
					_grass_spawner.world_bounds_min = Vector2(grid_min, grid_min)
					_grass_spawner.world_bounds_size = Vector2(grid_max - grid_min, grid_max - grid_min)
					_grass_spawner.chunk_size = float(config.get("grass_chunk_size", 16.0))
					_grass_spawner.clump_cell_size = float(config.get("clump_cell_size", 3.2))
					_grass_spawner.clumps_per_cell = int(config.get("clumps_per_cell", 3))
					_grass_spawner.instances_per_clump = int(config.get("instances_per_clump", 9))
					_grass_spawner.clump_radius = float(config.get("clump_radius", 0.96))
					_grass_spawner.wildflower_chance = float(config.get("wildflower_chance", 0.14))
					_grass_spawner.clover_patch_density = float(config.get("clover_patch_density", 0.56))
					_grass_spawner.scatter_seed = int(config.get("seed", 424299))
					_grass_spawner.fade_start = 76.0
					_grass_spawner.fade_end = 102.0
					_grass_spawner.visibility_range_end = 110.0
					_grass_spawner.altitude_cutoff_agl = float(config.get("altitude_cutoff_agl", 80.0))
					_dressing_root.add_child(_grass_spawner)

					grass_stats = _grass_spawner.bake_from_sampler(sampler, st["grass_excl_cb"], st["poppy_zone_cb"], _terrain_maps)
					cnt_grass = int(grass_stats.get("grass", 0))
					cnt_sedge = int(grass_stats.get("sedge", 0))
					cnt_flower = int(grass_stats.get("flowers", 0))

				st["cnt_grass"] = cnt_grass
				st["cnt_sedge"] = cnt_sedge
				st["cnt_flower"] = cnt_flower
				st["grass_stats"] = grass_stats
				st["stage"] = "wheat"
				stage = "wheat"
				if not sync_flush:
					return false
			"wheat":
				var wheat_tfs: Array = st["wheat_tfs"]
				var wheat_cols: Array = st["wheat_cols"]
				var cnt_wheat: int = int(st["cnt_wheat"])

				# 2. Dense Furrow-Aligned 3D Golden Wheat / Barley Fields
				var wheat_fields: Array = []
				if has_wheat_rects:
					for wr in custom_wheat_rects:
						if wr is Rect2:
							var r: Rect2 = wr
							wheat_fields.append([r.get_center(), r.size * 0.5])
				elif not has_exclude_cb:
					wheat_fields = [
						[Vector2(-118.0, -4.0), Vector2(14.6, 10.6)],
						[Vector2(-76.0, 48.0), Vector2(15.6, 9.6)],
						[Vector2(92.0, -52.0), Vector2(15.6, 10.6)],
						[Vector2(104.0, 12.0), Vector2(14.6, 10.6)],
					]
				for wf in wheat_fields:
					var center: Vector2 = wf[0]
					var half: Vector2 = wf[1]
					var step_x := 0.72
					var step_z := 0.78
					var wx := center.x - half.x
					while wx <= center.x + half.x:
						var wz := center.y - half.y
						while wz <= center.y + half.y:
							var jx := wx + rng.randf_range(-0.28, 0.28)
							var jz := wz + rng.randf_range(-0.28, 0.28)
							var valid_w := false
							if has_wheat_rects:
								valid_w = (not has_exclude_cb) or (not bool(exclude_cb.call(jx, jz)))
							else:
								valid_w = (not _is_inside_excl_box(jx, jz, excl_boxes)) and (_crop_gold_sdf(jx, jz) < 0.2)
							if valid_w:
								var ci := _cell_index_cfg(jx, jz, grid_min, cell_size, grid_cells)
								var gy: float = _sample_y(layout_owner, jx, jz) - 0.03
								var sc_y := rng.randf_range(0.86, 1.24)
								var sc_xz := rng.randf_range(0.92, 1.28)
								var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_xz, sc_y, sc_xz)), Vector3(jx, gy, jz))
								var w_var := rng.randf_range(0.88, 1.12)
								(wheat_tfs[ci] as Array).append(xf)
								(wheat_cols[ci] as Array).append(Color(w_var * 1.04, w_var * 0.96, w_var * 0.72))
								cnt_wheat += 1
							wz += step_z
						wx += step_x

				st["cnt_wheat"] = cnt_wheat
				st["stage"] = "reeds"
				stage = "reeds"
				if not sync_flush:
					return false
			"reeds":
				var reed_tfs: Array = st["reed_tfs"]
				var reed_cols: Array = st["reed_cols"]
				var cnt_reed: int = int(st["cnt_reed"])

				# 3. Reeds & Cattails hugging natural banks / shallow water edges
				if has_water_edge_cb:
					var reed_attempts := int(config.get("reed_attempts", 18000))
					var reed_cap := int(config.get("reed_cap", 2400))
					for _r in range(reed_attempts):
						if cnt_reed >= reed_cap:
							break
						var rx := rng.randf_range(grid_min + 2.0, grid_max - 2.0)
						var rz := rng.randf_range(grid_min + 2.0, grid_max - 2.0)
						if not bool(water_edge_cb.call(rx, rz)):
							continue
						var ci := _cell_index_cfg(rx, rz, grid_min, cell_size, grid_cells)
						var ty: float = _sample_y(layout_owner, rx, rz)
						var ry: float = maxf(waterline_y - 0.08, ty - 0.12)
						var rs := rng.randf_range(0.88, 1.44)
						var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.92, 1.28), rs)), Vector3(rx, ry, rz))
						var rt := rng.randf_range(0.86, 1.12)
						(reed_tfs[ci] as Array).append(xf)
						(reed_cols[ci] as Array).append(Color(rt, rt * 1.02, rt * 0.88))
						cnt_reed += 1
				elif not has_exclude_cb:
					for _r in range(1350):
						var rz := rng.randf_range(-140.0, 140.0)
						if absf(rz) < 6.0 or (rz > 14.0 and rz < 29.0) or absf(rz - 90.0) < 5.5:
							continue
						var side_e := rng.randf() < 0.5
						var rx := rng.randf_range(19.65, 20.65) if side_e else rng.randf_range(11.35, 12.35)
						if _is_inside_excl_box(rx, rz, excl_boxes):
							continue
						var ci := _cell_index_cfg(rx, rz, grid_min, cell_size, grid_cells)
						var ry: float = -0.52 if (rx > 12.2 and rx < 19.8) else (_sample_y(layout_owner, rx, rz) - 0.12)
						var rs := rng.randf_range(0.85, 1.38)
						var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.92, 1.24), rs)), Vector3(rx, ry, rz))
						var rt := rng.randf_range(0.86, 1.12)
						(reed_tfs[ci] as Array).append(xf)
						(reed_cols[ci] as Array).append(Color(rt, rt * 1.02, rt * 0.88))
						cnt_reed += 1

				st["cnt_reed"] = cnt_reed
				st["stage"] = "ferns"
				stage = "ferns"
				if not sync_flush:
					return false
			"ferns":
				var fern_tfs: Array = st["fern_tfs"]
				var fern_cols: Array = st["fern_cols"]
				var cnt_fern: int = int(st["cnt_fern"])
				var tree_positions: Array = st["tree_positions"]

				# 4. Woodland Ferns clustering organically around tree bases + optional woodland_cb
				for tp_v in tree_positions:
					var tp: Vector2 = tp_v
					if not has_exclude_cb and absf(tp.x + 1.8) < 14.0 and absf(tp.y) < 14.0:
						continue
					var f_cnt := rng.randi_range(6, 11)
					for _f in range(f_cnt):
						var ang := rng.randf_range(0.0, TAU)
						var dist := rng.randf_range(0.95, 2.95)
						var fx := tp.x + cos(ang) * dist
						var fz := tp.y + sin(ang) * dist
						if fx < grid_min + 1.0 or fx > grid_max - 1.0 or fz < grid_min + 1.0 or fz > grid_max - 1.0:
							continue
						if has_exclude_cb:
							if bool(exclude_cb.call(fx, fz)):
								continue
						else:
							if fx > 11.4 and fx < 20.6:
								continue
							if _is_on_cobble_or_road(fx, fz) or _is_inside_excl_box(fx, fz, excl_boxes):
								continue
						var ci := _cell_index_cfg(fx, fz, grid_min, cell_size, grid_cells)
						var fy: float = _sample_y(layout_owner, fx, fz) - 0.02
						var fs := rng.randf_range(0.80, 1.35)
						var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fs, fs, fs)), Vector3(fx, fy, fz))
						var ft := rng.randf_range(0.85, 1.12)
						(fern_tfs[ci] as Array).append(xf)
						(fern_cols[ci] as Array).append(Color(ft * 0.90, ft * 1.05, ft * 0.86))
						cnt_fern += 1

				if has_woodland_cb:
					var fern_attempts := int(config.get("woodland_fern_attempts", 8000))
					var fern_cap := int(config.get("woodland_fern_cap", 1800))
					var added_wood := 0
					for _wf in range(fern_attempts):
						if added_wood >= fern_cap:
							break
						var fx := rng.randf_range(grid_min + 2.0, grid_max - 2.0)
						var fz := rng.randf_range(grid_min + 2.0, grid_max - 2.0)
						if not bool(woodland_cb.call(fx, fz)):
							continue
						if has_exclude_cb and bool(exclude_cb.call(fx, fz)):
							continue
						var ci := _cell_index_cfg(fx, fz, grid_min, cell_size, grid_cells)
						var fy: float = _sample_y(layout_owner, fx, fz) - 0.02
						var fs := rng.randf_range(0.85, 1.42)
						var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fs, fs, fs)), Vector3(fx, fy, fz))
						var ft := rng.randf_range(0.82, 1.12)
						(fern_tfs[ci] as Array).append(xf)
						(fern_cols[ci] as Array).append(Color(ft * 0.88, ft * 1.06, ft * 0.84))
						cnt_fern += 1
						added_wood += 1

				st["cnt_fern"] = cnt_fern
				st["stage"] = "emit_and_lilies"
				stage = "emit_and_lilies"
				if not sync_flush:
					return false
			"emit_and_lilies":
				var mat_wheat: ShaderMaterial = _shared_mats[0]
				var mat_reed: ShaderMaterial = _shared_mats[1]
				var mat_fern: ShaderMaterial = _shared_mats[2]

				var grass_stats: Dictionary = st["grass_stats"]
				var batches := int(grass_stats.get("chunks", 0))
				batches += _emit_chunk_meshes("WheatChunk", _mesh_wheat, mat_wheat, st["wheat_tfs"], st["wheat_cols"], 154.0, grid_min, cell_size, grid_cells)
				batches += _emit_chunk_meshes("ReedChunk", _mesh_reed, mat_reed, st["reed_tfs"], st["reed_cols"], 110.0, grid_min, cell_size, grid_cells)
				batches += _emit_chunk_meshes("FernChunk", _mesh_fern, mat_fern, st["fern_tfs"], st["fern_cols"], 84.0, grid_min, cell_size, grid_cells)

				# 5. Canal / Fen water lily pads & subtle cream blossoms
				if has_water_surface_cb:
					batches += _build_custom_lilies(rng, grid_min, grid_max, waterline_y, water_surface_cb, int(config.get("lily_cap", 260)))
				elif not has_exclude_cb:
					batches += _build_canal_lilies(rng)

				_stats = {
					"grass": int(st["cnt_grass"]),
					"sedge": int(st["cnt_sedge"]),
					"wheat": int(st["cnt_wheat"]),
					"reeds": int(st["cnt_reed"]),
					"flowers": int(st["cnt_flower"]),
					"ferns": int(st["cnt_fern"]),
					"grass_chunks": int(grass_stats.get("chunks", 0)),
					"batches": batches,
				}
				_chunk_build.clear()
				return true
	return true


func _emit_chunk_meshes(
	prefix: String,
	mesh: ArrayMesh,
	mat: Material,
	tfs_cells: Array,
	cols_cells: Array,
	vis_end: float,
	grid_min: float,
	cell_size: float,
	grid_cells: int
) -> int:
	var created := 0
	for ci in range(tfs_cells.size()):
		var tfs: Array = tfs_cells[ci]
		if tfs.is_empty():
			continue
		var cols: Array = cols_cells[ci]
		var ix := ci % grid_cells
		var iz := int(ci / grid_cells)
		var y_sum := 0.0
		for xf_v in tfs:
			y_sum += (xf_v as Transform3D).origin.y
		var chunk_origin := Vector3(
			grid_min + (float(ix) + 0.5) * cell_size,
			y_sum / float(tfs.size()),
			grid_min + (float(iz) + 0.5) * cell_size
		)

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = tfs.size()
		for k in range(tfs.size()):
			var w_xf: Transform3D = tfs[k]
			mm.set_instance_transform(k, Transform3D(w_xf.basis, w_xf.origin - chunk_origin))
			mm.set_instance_color(k, cols[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [prefix, ci]
		mmi.position = chunk_origin
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = vis_end
		_dressing_root.add_child(mmi)
		created += 1
	return created


func _build_custom_lilies(
	rng: RandomNumberGenerator,
	grid_min: float,
	grid_max: float,
	waterline_y: float,
	water_surface_cb: Callable,
	lily_cap: int
) -> int:
	var lily_tfs: Array[Transform3D] = []
	var bloom_tfs: Array[Transform3D] = []
	var attempts := maxi(lily_cap * 32, 3200)
	for _l in range(attempts):
		if lily_tfs.size() >= lily_cap:
			break
		var lx := rng.randf_range(grid_min + 2.0, grid_max - 2.0)
		var lz := rng.randf_range(grid_min + 2.0, grid_max - 2.0)
		if not bool(water_surface_cb.call(lx, lz)):
			continue
		var ls := rng.randf_range(0.68, 1.42)
		lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, waterline_y + 0.02, lz)))
		if rng.randf() < 0.20:
			bloom_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.18)), Vector3(lx, waterline_y + 0.05, lz)))
	return _emit_lily_multimeshes(lily_tfs, bloom_tfs)


func _build_canal_lilies(rng: RandomNumberGenerator) -> int:
	var lily_tfs: Array[Transform3D] = []
	var bloom_tfs: Array[Transform3D] = []
	for _l in range(160):
		var lz := rng.randf_range(-136.0, 136.0)
		if absf(lz) < 4.0 or absf(lz - 23.5) < 2.8 or absf(lz - 90.0) < 4.2:
			continue
		var lx := rng.randf_range(12.85, 13.85) if rng.randf() < 0.5 else rng.randf_range(18.15, 19.15)
		var ls := rng.randf_range(0.68, 1.38)
		lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, -0.44, lz)))
		if rng.randf() < 0.18:
			bloom_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.15)), Vector3(lx, -0.41, lz)))
	return _emit_lily_multimeshes(lily_tfs, bloom_tfs)


func _emit_lily_multimeshes(lily_tfs: Array[Transform3D], bloom_tfs: Array[Transform3D]) -> int:
	if lily_tfs.is_empty():
		return 0
	var mm_lily := MultiMesh.new()
	mm_lily.transform_format = MultiMesh.TRANSFORM_3D
	var lily_mesh := CylinderMesh.new()
	lily_mesh.top_radius = 0.24
	lily_mesh.bottom_radius = 0.24
	lily_mesh.height = 0.02
	lily_mesh.radial_segments = 9
	var lily_mat := StandardMaterial3D.new()
	lily_mat.albedo_color = Color(0.18, 0.30, 0.13)
	lily_mat.roughness = 0.72
	lily_mesh.material = lily_mat
	mm_lily.mesh = lily_mesh
	mm_lily.instance_count = lily_tfs.size()
	for k in range(lily_tfs.size()):
		mm_lily.set_instance_transform(k, lily_tfs[k])
	var mmi_lily := MultiMeshInstance3D.new()
	mmi_lily.name = "CanalLilyPads"
	mmi_lily.multimesh = mm_lily
	mmi_lily.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi_lily.visibility_range_end = 110.0
	_dressing_root.add_child(mmi_lily)

	if bloom_tfs.is_empty():
		return 1
	var mm_bl := MultiMesh.new()
	mm_bl.transform_format = MultiMesh.TRANSFORM_3D
	var bl_mesh := SphereMesh.new()
	bl_mesh.radius = 0.08
	bl_mesh.height = 0.07
	bl_mesh.radial_segments = 6
	bl_mesh.rings = 3
	var bl_mat := StandardMaterial3D.new()
	bl_mat.albedo_color = Color(0.95, 0.91, 0.80)
	bl_mat.roughness = 0.65
	bl_mesh.material = bl_mat
	mm_bl.mesh = bl_mesh
	mm_bl.instance_count = bloom_tfs.size()
	for k in range(bloom_tfs.size()):
		mm_bl.set_instance_transform(k, bloom_tfs[k])
	var mmi_bl := MultiMeshInstance3D.new()
	mmi_bl.name = "CanalLilyBlooms"
	mmi_bl.multimesh = mm_bl
	mmi_bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi_bl.visibility_range_end = 85.0
	_dressing_root.add_child(mmi_bl)
	return 2


func _sample_y(layout_owner, x: float, z: float) -> float:
	if layout_owner == null:
		return 0.0
	if layout_owner.has_method("sample_ground_y"):
		return float(layout_owner.sample_ground_y(x, z))
	if layout_owner.has_method("_y"):
		return float(layout_owner._y(x, z))
	return 0.0


func _alloc_cell_arrays(n: int) -> Array:
	var arr: Array = []
	arr.resize(n)
	for i in range(n):
		arr[i] = []
	return arr


func _cell_index(x: float, z: float, cell_size: float) -> int:
	return _cell_index_cfg(x, z, GRID_MIN, cell_size, GRID_CELLS)


func _cell_index_cfg(x: float, z: float, grid_min: float, cell_size: float, grid_cells: int) -> int:
	var ix := clampi(int(floor((x - grid_min) / cell_size)), 0, grid_cells - 1)
	var iz := clampi(int(floor((z - grid_min) / cell_size)), 0, grid_cells - 1)
	return iz * grid_cells + ix


func _custom_wheat_sdf(x: float, z: float, wheat_rects: Array) -> float:
	var wp := Vector2(x, z)
	var best := 999.0
	for wr in wheat_rects:
		if wr is Rect2:
			var r: Rect2 = wr
			var d := _sd_round_box(wp - r.get_center(), r.size * 0.5, 1.4)
			if d < best:
				best = d
	return best


# ---------------------------------------------------------------------------
# Exact Road / Cobble / Crop / Building Exclusion Masks
# ---------------------------------------------------------------------------

func _sd_round_box(p: Vector2, b: Vector2, r: float) -> float:
	var q := Vector2(absf(p.x) - b.x + r, absf(p.y) - b.y + r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


func _sd_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var denom := maxf(ba.dot(ba), 0.0001)
	var h := clampf(pa.dot(ba) / denom, 0.0, 1.0)
	return (pa - ba * h).length()


func _crop_gold_sdf(x: float, z: float) -> float:
	var wp := Vector2(x, z)
	var d1 := _sd_round_box(wp - Vector2(-118.0, -4.0), Vector2(15.0, 11.0), 2.2)
	var d2 := _sd_round_box(wp - Vector2(-76.0, 48.0), Vector2(16.0, 10.0), 2.2)
	var d4 := _sd_round_box(wp - Vector2(92.0, -52.0), Vector2(16.0, 11.0), 2.2)
	var d5 := _sd_round_box(wp - Vector2(104.0, 12.0), Vector2(15.0, 11.0), 2.2)
	return minf(minf(d1, d2), minf(d4, d5))


func _is_on_cobble_or_road(x: float, z: float) -> bool:
	var wp := Vector2(x, z)
	# Core cobbles
	if _sd_round_box(wp - Vector2(-1.8, 0.0), Vector2(12.6, 11.8), 2.4) < 0.35:
		return true
	if _sd_round_box(wp - Vector2(-2.0, -24.0), Vector2(3.5, 14.8), 0.8) < 0.35:
		return true
	if _sd_round_box(wp - Vector2(-2.0, -44.0), Vector2(5.4, 4.6), 1.8) < 0.35:
		return true
	if _sd_segment(wp, Vector2(-11.0, -10.0), Vector2(-42.0, -46.0)) < 2.65:
		return true
	if _sd_round_box(wp - Vector2(9.8, 0.0), Vector2(3.8, 2.5), 0.8) < 0.25:
		return true
	if _sd_round_box(wp - Vector2(25.5, 0.0), Vector2(6.8, 2.4), 0.8) < 0.25:
		return true
	if _sd_round_box(wp - Vector2(11.1, 4.0), Vector2(1.85, 30.2), 0.5) < 0.25:
		return true

	# Village lanes & country tracks
	if _sd_segment(wp, Vector2(-20.5, -15.0), Vector2(-20.5, 29.0)) < 2.65:
		return true
	if _sd_segment(wp, Vector2(-3.0, 11.0), Vector2(-3.0, 46.0)) < 2.55:
		return true
	if _sd_segment(wp, Vector2(-3.0, 23.5), Vector2(24.0, 23.5)) < 2.25:
		return true
	# Church pilgrimage path
	if _sd_segment(wp, Vector2(-2.0, -46.0), Vector2(-6.0, -68.0)) < 2.4:
		return true
	if _sd_segment(wp, Vector2(-6.0, -68.0), Vector2(-14.0, -88.0)) < 2.3:
		return true
	if _sd_segment(wp, Vector2(-14.0, -88.0), Vector2(-16.0, -98.0)) < 2.4:
		return true
	if _sd_segment(wp, Vector2(-14.0, -88.0), Vector2(-40.0, -90.0)) < 2.0:
		return true
	if _sd_segment(wp, Vector2(-10.0, -80.0), Vector2(1.0, -84.0)) < 2.0:
		return true
	if _sd_segment(wp, Vector2(-16.0, -97.0), Vector2(-16.0, -113.0)) < 1.8:
		return true
	# Farm road & yard
	if _sd_segment(wp, Vector2(-20.5, 8.0), Vector2(-48.0, 10.0)) < 2.45:
		return true
	if _sd_segment(wp, Vector2(-48.0, 10.0), Vector2(-74.0, 18.0)) < 2.45:
		return true
	if _sd_segment(wp, Vector2(-74.0, 18.0), Vector2(-96.0, 24.0)) < 2.55:
		return true
	if _sd_round_box(wp - Vector2(-98.0, 24.0), Vector2(12.2, 7.8), 2.5) < 0.25:
		return true
	# Windmill Ridge cart track
	if _sd_segment(wp, Vector2(29.0, 0.0), Vector2(54.0, -4.0)) < 2.45:
		return true
	if _sd_segment(wp, Vector2(54.0, -4.0), Vector2(78.0, -12.0)) < 2.35:
		return true
	if _sd_segment(wp, Vector2(78.0, -12.0), Vector2(106.0, -23.0)) < 2.45:
		return true
	# NW Steenweg
	if _sd_segment(wp, Vector2(-42.0, -46.0), Vector2(-82.0, -88.0)) < 2.65:
		return true
	if _sd_segment(wp, Vector2(-82.0, -88.0), Vector2(-124.0, -126.0)) < 2.55:
		return true
	# South towpaths & SE woodlot track
	if _sd_segment(wp, Vector2(11.0, 32.0), Vector2(11.0, 112.0)) < 2.0:
		return true
	if _sd_segment(wp, Vector2(24.5, 33.0), Vector2(25.5, 110.0)) < 2.1:
		return true
	if _sd_segment(wp, Vector2(25.0, 36.0), Vector2(54.0, 56.0)) < 2.1:
		return true
	if _sd_segment(wp, Vector2(54.0, 56.0), Vector2(82.0, 76.0)) < 2.1:
		return true
	return false


func _collect_building_exclusions(data: Dictionary) -> Array:
	var boxes: Array = [
		# Core hero landmarks & churchyard
		[-13.5, -6.5, 5.8, 5.2],   # Tavern
		[-11.5, 8.5, 5.2, 4.6],    # Smithy
		[-16.5, 0.5, 6.2, 5.0],    # Guildhall
		[7.2, 22.5, 4.8, 5.8],     # Quay Warehouse
		[22.6, 33.5, 4.8, 5.4],    # Watermill
		[-16.0, -116.0, 7.6, 9.8], # St. Martin's Church
		[112.0, -24.0, 4.6, 4.6],  # Post Windmill
		[-82.0, -88.0, 4.2, 4.2],  # NW Toll-Gate
		[-75.0, -81.0, 2.2, 2.2],  # Wayside Shrine
		[34.5, -14.0, 3.6, 2.8],   # GardenPlotE1
		[35.0, -7.8, 3.4, 2.7],    # GardenPlotE2
	]
	for b in data.get("buildings", []):
		var p_arr: Array = b.get("pos", [0.0, 0.0])
		var px := float(p_arr[0])
		var pz := float(p_arr[1])
		var glb := str(b.get("glb", ""))
		var hx := 4.4
		var hz := 4.0
		if glb.find("longhouse") != -1 or glb.find("tithe") != -1 or glb.find("barn") != -1:
			hx = 7.4
			hz = 5.4
		elif glb.find("player_house") != -1 or glb.find("parsonage") != -1 or glb.find("rowhouse") != -1:
			hx = 5.2
			hz = 4.6
		elif glb.find("shed") != -1 or glb.find("hut") != -1 or glb.find("leanto") != -1:
			hx = 3.6
			hz = 3.2
		boxes.append([px, pz, hx, hz])
	return boxes


func _is_inside_excl_box(x: float, z: float, boxes: Array) -> bool:
	for b in boxes:
		if absf(x - float(b[0])) < float(b[2]) and absf(z - float(b[1])) < float(b[3]):
			return true
	return false


# ---------------------------------------------------------------------------
# Pure-Opaque Low-Overdraw Procedural Meshes & Shared Interactive Wind Shaders
# ---------------------------------------------------------------------------

func _ensure_meshes_and_materials() -> void:
	if _mesh_wheat != null:
		return

	_mesh_wheat = _build_wheat_cluster_mesh()
	_mesh_reed = _build_canal_reed_mesh()
	_mesh_fern = _build_fern_cluster_mesh()

	_shared_mats = [
		# 0: Golden wheat fields (high tip backlight, gentle waves, wide visibility)
		_make_layer_shader(120.0, 148.0, 0.24, 1.35, Color(1.06, 0.94, 0.48), 0.72, 0.90),
		# 1: Canal reeds & cattails
		_make_layer_shader(80.0, 106.0, 0.20, 1.25, Color(0.84, 0.96, 0.44), 0.50, 0.75),
		# 2: Woodland ferns
		_make_layer_shader(62.0, 82.0, 0.14, 1.40, Color(0.76, 0.98, 0.42), 0.46, 0.72),
	]


func _make_layer_shader(
	fade_start: float,
	fade_end: float,
	wind_strength: float,
	wind_speed: float,
	tip_tint: Color,
	backlight_strength: float,
	biome_tip_mix: float
) -> ShaderMaterial:
	var smat := ShaderMaterial.new()
	smat.shader = SeamlessGrassShader
	smat.set_shader_parameter("use_variant_collapse", false)
	smat.set_shader_parameter("use_biome_map", false)
	smat.set_shader_parameter("fade_start", fade_start)
	smat.set_shader_parameter("fade_end", fade_end)
	smat.set_shader_parameter("wind_strength", wind_strength)
	smat.set_shader_parameter("wind_speed", wind_speed)
	smat.set_shader_parameter("tip_tint", tip_tint)
	smat.set_shader_parameter("backlight_strength", backlight_strength)
	smat.set_shader_parameter("biome_tip_mix", biome_tip_mix)
	smat.set_shader_parameter("enable_uv_flutter", false)
	return smat


func _add_curved_blade(
	st: SurfaceTool,
	base_pos: Vector3,
	dir_xz: Vector2,
	width: float,
	height: float,
	splay: float,
	c_base: Color,
	c_mid: Color,
	c_tip: Color
) -> void:
	var dir := dir_xz.normalized()
	var perp := Vector3(-dir.y, 0.0, dir.x)
	var fwd := Vector3(dir.x, 0.0, dir.y)
	var p0 := base_pos - perp * width
	var p1 := base_pos + perp * width
	var p2 := base_pos + perp * (width * 0.55) + fwd * (splay * 0.48) + Vector3(0.0, height * 0.58, 0.0)
	var p3 := base_pos - perp * (width * 0.55) + fwd * (splay * 0.48) + Vector3(0.0, height * 0.58, 0.0)
	var tip := base_pos + fwd * splay + Vector3(0.0, height, 0.0)
	for tri in [
		[p0, c_base, Vector2(0.0, 0.0)], [p1, c_base, Vector2(1.0, 0.0)], [p2, c_mid, Vector2(1.0, 0.58)],
		[p0, c_base, Vector2(0.0, 0.0)], [p2, c_mid, Vector2(1.0, 0.58)], [p3, c_mid, Vector2(0.0, 0.58)],
		[p3, c_mid, Vector2(0.0, 0.58)], [p2, c_mid, Vector2(1.0, 0.58)], [tip, c_tip, Vector2(0.5, 1.0)],
	]:
		st.set_normal(perp)
		st.set_uv(tri[2])
		st.set_uv2(Vector2.ZERO)
		st.set_color(tri[1])
		st.add_vertex(tri[0])


func _build_wheat_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 5
	var c_base := Color(0.42, 0.34, 0.14)
	var c_mid := Color(0.68, 0.56, 0.22)
	var c_tip := Color(0.84, 0.72, 0.30)
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + float(i % 2) * 0.35
		var dir := Vector2(cos(ang), sin(ang))
		var base := Vector3(dir.x * 0.14, 0.0, dir.y * 0.14)
		var h := 0.78 + float(i % 3) * 0.09
		var splay := 0.14 + float(i % 2) * 0.06
		_add_curved_blade(st, base, dir, 0.032, h * 0.85, splay * 0.8, c_base, c_mid, c_mid)
		# Plump tapered golden wheat ear head at top of stalk
		var head_base := base + Vector3(dir.x * splay * 0.7, h * 0.76, dir.y * splay * 0.7)
		var head_tip := base + Vector3(dir.x * splay * 1.15, h * 1.08, dir.y * splay * 1.15)
		var perp := Vector3(-dir.y, 0.0, dir.x) * 0.052
		var perp_n := Vector3(-dir.y, 0.0, dir.x).normalized()
		for tri in [
			[head_base - perp, c_mid, Vector2(0.0, 0.78)], [head_base + perp, c_mid, Vector2(1.0, 0.78)], [head_tip, c_tip, Vector2(0.5, 1.0)],
		]:
			st.set_normal(perp_n)
			st.set_uv(tri[2])
			st.set_uv2(Vector2(0.0, 1.0))
			st.set_color(tri[1])
			st.add_vertex(tri[0])
		var fwd := Vector3(dir.x, 0.0, dir.y) * 0.052
		var fwd_n := Vector3(dir.x, 0.0, dir.y).normalized()
		for tri in [
			[head_base - fwd, c_mid, Vector2(0.0, 0.78)], [head_base + fwd, c_mid, Vector2(1.0, 0.78)], [head_tip, c_tip, Vector2(0.5, 1.0)],
		]:
			st.set_normal(fwd_n)
			st.set_uv(tri[2])
			st.set_uv2(Vector2(0.0, 1.0))
			st.set_color(tri[1])
			st.add_vertex(tri[0])
	return st.commit()


func _build_canal_reed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_base := Color(0.14, 0.22, 0.09)
	var c_mid := Color(0.28, 0.39, 0.16)
	var c_tip := Color(0.46, 0.50, 0.22)
	var c_cat := Color(0.26, 0.15, 0.08) # Velvet brown cattail head
	for i in range(5):
		var ang := (float(i) / 5.0) * TAU + 0.12
		var dir := Vector2(cos(ang), sin(ang))
		var base := Vector3(dir.x * 0.09, 0.0, dir.y * 0.09)
		var h := 0.88 + float(i % 3) * 0.18
		var splay := 0.14 + float(i % 2) * 0.10
		_add_curved_blade(st, base, dir, 0.036, h, splay, c_base, c_mid, c_tip)
		if i < 2:
			var cb := base + Vector3(dir.x * splay * 0.72, h * 0.72, dir.y * splay * 0.72)
			var ct := base + Vector3(dir.x * splay * 0.90, h * 0.92, dir.y * splay * 0.90)
			var p := Vector3(-dir.y, 0.0, dir.x) * 0.044
			var pn := Vector3(-dir.y, 0.0, dir.x).normalized()
			for tri in [
				[cb - p, c_cat, Vector2(0.0, 0.75)], [cb + p, c_cat, Vector2(1.0, 0.75)], [ct + p, c_cat, Vector2(1.0, 0.95)],
				[cb - p, c_cat, Vector2(0.0, 0.75)], [ct + p, c_cat, Vector2(1.0, 0.95)], [ct - p, c_cat, Vector2(0.0, 0.95)],
			]:
				st.set_normal(pn)
				st.set_uv(tri[2])
				st.set_uv2(Vector2(0.0, 1.0))
				st.set_color(tri[1])
				st.add_vertex(tri[0])
	return st.commit()


func _build_fern_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 5
	var c_base := Color(0.14, 0.24, 0.09)
	var c_mid := Color(0.24, 0.40, 0.14)
	var c_tip := Color(0.38, 0.52, 0.18)
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + float(i % 2) * 0.2
		var dir := Vector2(cos(ang), sin(ang))
		_add_curved_blade(st, Vector3(dir.x * 0.05, 0.0, dir.y * 0.05), dir, 0.135, 0.36 + float(i % 2) * 0.08, 0.58, c_base, c_mid, c_tip)
	return st.commit()
