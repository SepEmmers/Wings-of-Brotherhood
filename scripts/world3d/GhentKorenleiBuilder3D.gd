class_name GhentKorenleiBuilder3D
extends RefCounted

## Builds the flagship 280m x 280m "Ghent Korenlei & Gravensteen" Full-3D map
## (X, Z in [-140, +140]):
##   - Twin Flemish canal-front stepped-gable guildhouse quays (Korenlei & Graslei)
##   - Shimmering River Leie S-curve canal + recessed Korenlei barge basin + Gravensteen moat
##   - Arched Sint-Michielsbrug stone bridge with sloped walkable ramp deck & lanterns
##   - Fortified dark-limestone Gravensteen Castle Keep, 4 round turrets, moat drawbridge,
##     Moat Drainage Culvert (Stage-1 Dragon [V]), and Toll-Master's Gilded Silk Coffer
##   - Canal Toll-Chain & Winch blocking the Brotherhood Smuggler Barge
##   - Vrijdagmarkt bazaar square, St. Nicholas Parish Church, Patershol quarter, Brabantpoort
##   - Forward+ GoldenHourEnvironment, 96x96 splat terrain, horizon ring, 24 physics props

const LAYOUT_JSON_PATH := "res://data/ghent_korenlei_layout.json"
const TerrainMath := preload("res://scripts/world3d/GhentTerrainMath3D.gd")
const GoldenHourEnvScript := preload("res://scripts/3d/golden_hour_environment.gd")
const ProceduralMaterialsScript := preload("res://scripts/3d/procedural_materials.gd")
const ProceduralTreesScript := preload("res://scripts/village3d/Village3DProceduralTrees.gd")
const FoliageSystemScript := preload("res://scripts/village3d/Village3DFoliageSystem.gd")

# Duck-typed interface expected by WorldClock3D, InteriorManager3D, SandboxPhysics3D, and audits
var loader = null
var world_root: Node3D = null
var golden_env = null
var proc_materials = null
var sun_light: DirectionalLight3D = null
var sky_mat: ProceduralSkyMaterial = null
var world_env: WorldEnvironment = null
var lantern_lights: Array[OmniLight3D] = []
var physics_props: Array[RigidBody3D] = []
var water_mesh: MeshInstance3D = null
var settlement_layout = null
var foliage_system: Village3DFoliageSystem = null
var procedural_trees: Village3DProceduralTrees = null
var terrain_splat_mat: ShaderMaterial = null
var water_shader_mat: ShaderMaterial = null
var current_mood: String = "afternoon"
var open_world_mode: bool = false
var windmill_sails_pivot: Node3D = null
var watermill_wheel_pivot: Node3D = null

# Signature caper & landmark references
var toll_chain_node: Node3D = null
var toll_winch_wheel: Node3D = null
var smuggler_barge_node: Node3D = null
var korenlei_barge_node: Node3D = null
var silk_coffer_node: Node3D = null
var silk_coffer_lid: Node3D = null
var culvert_grate_node: Node3D = null

var _layout_root: Node3D = null
var _json_lanterns: Array[Node3D] = []
var _prop_spawns: Array[Dictionary] = []
var _mat_cache: Dictionary = {}
var _elapsed: float = 0.0
var _chain_broken: bool = false
var _chain_drop_t: float = 0.0
var _coffer_opened: bool = false
var _has_foliage_built: bool = false
var _coffer_light: OmniLight3D = null
var _chunk_state: Dictionary = {}
var _chunk_base_state: Dictionary = {}


static func get_required_glb_names() -> PackedStringArray:
	var seen: Dictionary = {}
	var out: PackedStringArray = PackedStringArray()
	for base_glb in ["lantern_post", "physics_crate", "physics_barrel", "powder_keg", "wooden_rowboat"]:
		seen[base_glb] = true
		out.append(base_glb)
	if FileAccess.file_exists(LAYOUT_JSON_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_JSON_PATH))
		if parsed is Dictionary:
			for b in (parsed as Dictionary).get("buildings", []):
				var glb := str(b.get("glb", ""))
				if not glb.is_empty() and not seen.has(glb):
					seen[glb] = true
					out.append(glb)
	return out


func get_height_at(x: float, z: float) -> float:
	return sample_ground_y(x, z)


func sample_ground_y(x: float, z: float) -> float:
	if TerrainMath.is_on_bridge(x, z):
		return TerrainMath.bridge_deck_y(x)
	if TerrainMath.is_on_drawbridge(x, z):
		return TerrainMath.drawbridge_deck_y(x)
	return TerrainMath.sample_ground_y(x, z)


func sample_surface_type(world_pos: Vector3) -> String:
	return TerrainMath.sample_surface_type(world_pos)


func is_water_at(x: float, z: float) -> bool:
	return TerrainMath.is_water_at(x, z)


func begin_chunked_base(parent: Node3D, asset_loader) -> void:
	world_root = parent
	loader = asset_loader
	settlement_layout = self
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()
	_has_foliage_built = false
	_chain_broken = false
	_chain_drop_t = 0.0
	_coffer_opened = false
	_chunk_state.clear()
	_chunk_base_state.clear()

	proc_materials = ProceduralMaterialsScript.new(asset_loader)
	procedural_trees = ProceduralTreesScript.new()
	foliage_system = FoliageSystemScript.new()

	if not open_world_mode:
		_setup_environment()

	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var nx := 96
	var nz := 96
	var vcount := (nx + 1) * (nz + 1)
	var heights := PackedFloat32Array()
	heights.resize(vcount)
	var verts := PackedVector3Array()
	verts.resize(vcount)
	var normals := PackedVector3Array()
	normals.resize(vcount)
	var tangents := PackedFloat32Array()
	tangents.resize(vcount * 4)
	var uvs := PackedVector2Array()
	uvs.resize(vcount)
	var colors := PackedColorArray()
	colors.resize(vcount)

	_chunk_base_state = {
		"stage": "terrain_heights",
		"terrain": terrain,
		"half": 142.0,
		"nx": nx,
		"nz": nz,
		"row": 0,
		"heights": heights,
		"verts": verts,
		"normals": normals,
		"tangents": tangents,
		"uvs": uvs,
		"colors": colors,
		"setpieces_root": null,
		"sp_idx": 0,
	}


func step_chunked_base(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _chunk_base_state.is_empty():
		return true
	var stage: String = str(_chunk_base_state.get("stage", "done"))
	if stage == "done":
		return true
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	var half: float = float(_chunk_base_state["half"])
	var nx: int = int(_chunk_base_state["nx"])
	var nz: int = int(_chunk_base_state["nz"])
	var stride := nx + 1
	var step_x := (half * 2.0) / float(nx)
	var step_z := (half * 2.0) / float(nz)

	while stage != "done":
		match stage:
			"terrain_heights":
				var heights: PackedFloat32Array = _chunk_base_state["heights"]
				var row: int = int(_chunk_base_state["row"])
				while row <= nz:
					var z := lerpf(-half, half, float(row) / float(nz))
					var base := row * stride
					for ix in range(stride):
						var x := lerpf(-half, half, float(ix) / float(nx))
						heights[base + ix] = TerrainMath.sample_ground_y(x, z)
					row += 1
					if not sync_flush and (row & 3) == 0 and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				_chunk_base_state["row"] = row
				if row > nz:
					_chunk_base_state["stage"] = "terrain_verts"
					_chunk_base_state["row"] = 0
					stage = "terrain_verts"
				if not sync_flush:
					return false
			"terrain_verts":
				var heights: PackedFloat32Array = _chunk_base_state["heights"]
				var verts: PackedVector3Array = _chunk_base_state["verts"]
				var normals: PackedVector3Array = _chunk_base_state["normals"]
				var tangents: PackedFloat32Array = _chunk_base_state["tangents"]
				var uvs: PackedVector2Array = _chunk_base_state["uvs"]
				var colors: PackedColorArray = _chunk_base_state["colors"]
				var row: int = int(_chunk_base_state["row"])
				while row <= nz:
					var tz := float(row) / float(nz)
					var z := lerpf(-half, half, tz)
					var base := row * stride
					var row_u := maxi(row - 1, 0)
					var row_d := mini(row + 1, nz)
					var dz_span := float(row_d - row_u) * step_z
					for ix in range(stride):
						var tx := float(ix) / float(nx)
						var x := lerpf(-half, half, tx)
						var idx := base + ix
						var y := heights[idx]
						var ix_l := maxi(ix - 1, 0)
						var ix_r := mini(ix + 1, nx)
						var dx_span := float(ix_r - ix_l) * step_x
						var hl := heights[base + ix_l]
						var hr := heights[base + ix_r]
						var hd := heights[row_u * stride + ix]
						var hu := heights[row_d * stride + ix]
						var nrm := Vector3((hl - hr) / dx_span, 1.0, (hd - hu) / dz_span).normalized()
						var t_vec := Vector3(dx_span, hr - hl, 0.0).normalized()
						var b_vec := Vector3(0.0, hu - hd, dz_span)
						var t_sign := -1.0 if nrm.cross(t_vec).dot(b_vec) < 0.0 else 1.0

						var c_dist := TerrainMath.cobble_signed_dist(x, z)
						var r_dist := TerrainMath.road_signed_dist(x, z)
						var riv_d := TerrainMath.leie_signed_dist(x, z)
						var moat_d := TerrainMath.moat_signed_dist(x, z)

						var c_fade := 1.0
						if x > 86.0 and absf(z - 4.0) < 12.0:
							c_fade = 1.0 - smoothstep(88.0, 102.0, x)
						var w_cobble := (1.0 - smoothstep(-0.5, 1.2, c_dist)) * c_fade
						var w_road := (1.0 - smoothstep(-0.4, 1.6, r_dist)) * (1.0 - w_cobble * 0.85)
						var w_mud := (1.0 - smoothstep(-1.0, 2.5, minf(riv_d, moat_d))) * 0.85
						var w_dirt := clampf(maxf(w_road, w_mud), 0.0, 1.0)
						var w_rock := 1.0 - smoothstep(0.70, 0.84, nrm.y)

						verts[idx] = Vector3(x, y, z)
						normals[idx] = nrm
						uvs[idx] = Vector2(tx, tz)
						colors[idx] = Color(w_cobble, w_dirt, 0.0, w_rock)
						var t4 := idx * 4
						tangents[t4] = t_vec.x
						tangents[t4 + 1] = t_vec.y
						tangents[t4 + 2] = t_vec.z
						tangents[t4 + 3] = t_sign
					row += 1
					if not sync_flush and (row & 3) == 0 and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				_chunk_base_state["row"] = row
				if row > nz:
					_chunk_base_state["stage"] = "terrain_commit"
					stage = "terrain_commit"
				if not sync_flush:
					return false
			"terrain_commit":
				var indices := PackedInt32Array()
				indices.resize(nx * nz * 6)
				var k := 0
				for iz in range(nz):
					var r0 := iz * stride
					var r1 := r0 + stride
					for ix in range(nx):
						var a := r0 + ix
						var b := a + 1
						var c := r1 + ix + 1
						var d := r1 + ix
						indices[k] = a
						indices[k + 1] = b
						indices[k + 2] = c
						indices[k + 3] = a
						indices[k + 4] = c
						indices[k + 5] = d
						k += 6
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = _chunk_base_state["verts"]
				arrays[Mesh.ARRAY_NORMAL] = _chunk_base_state["normals"]
				arrays[Mesh.ARRAY_TANGENT] = _chunk_base_state["tangents"]
				arrays[Mesh.ARRAY_TEX_UV] = _chunk_base_state["uvs"]
				arrays[Mesh.ARRAY_COLOR] = _chunk_base_state["colors"]
				arrays[Mesh.ARRAY_INDEX] = indices

				var amesh := ArrayMesh.new()
				amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				terrain_splat_mat = _make_ghent_terrain_shader()

				var terrain: Node3D = _chunk_base_state["terrain"]
				var mi := MeshInstance3D.new()
				mi.name = "GhentTerrainVisual"
				mi.mesh = amesh
				mi.material_override = terrain_splat_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				terrain.add_child(mi)
				mi.create_trimesh_collision()

				_chunk_base_state.erase("heights")
				_chunk_base_state.erase("verts")
				_chunk_base_state.erase("normals")
				_chunk_base_state.erase("tangents")
				_chunk_base_state.erase("uvs")
				_chunk_base_state.erase("colors")
				_chunk_base_state["stage"] = "water_and_bounds"
				stage = "water_and_bounds"
				if not sync_flush:
					return false
			"water_and_bounds":
				if not open_world_mode:
					_build_horizon_ring()
				_build_water()
				if not open_world_mode:
					_build_perimeter_bounds()
				var setpieces_root := Node3D.new()
				setpieces_root.name = "GhentHeroSetpieces"
				world_root.add_child(setpieces_root)
				_chunk_base_state["setpieces_root"] = setpieces_root
				_chunk_base_state["sp_idx"] = 0
				_chunk_base_state["stage"] = "setpieces"
				stage = "setpieces"
				if not sync_flush:
					return false
			"setpieces":
				var sp_root: Node3D = _chunk_base_state["setpieces_root"]
				var sp_idx: int = int(_chunk_base_state["sp_idx"])
				while sp_idx < 6:
					match sp_idx:
						0: _build_quay_embankment_walls(sp_root)
						1: _build_sint_michielsbrug(sp_root)
						2: _build_north_canal_bridge(sp_root)
						3: _build_gravensteen_castle(sp_root)
						4: _build_canal_toll_chain_and_winch(sp_root)
						5: _build_river_barges(sp_root)
					sp_idx += 1
					if not sync_flush and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				_chunk_base_state["sp_idx"] = sp_idx
				if sp_idx >= 6:
					_chunk_base_state.clear()
					return true
				return false
	return true


func build_base(parent: Node3D, asset_loader) -> void:
	begin_chunked_base(parent, asset_loader)
	while not step_chunked_base(999.0, true):
		pass


func build_post_layout() -> void:
	_spawn_physics_props()
	set_time_mood("afternoon")


func build(parent: Node3D, asset_loader) -> void:
	var t0 := Time.get_ticks_msec()
	build_base(parent, asset_loader)
	hot_reload_layout(asset_loader)
	build_post_layout()
	var dt := Time.get_ticks_msec() - t0
	print("GHENT_KORENLEI_BUILD_MS=%d props=%d lanterns=%d" % [dt, physics_props.size(), lantern_lights.size()])


func reload_layout(asset_loader = null) -> int:
	return hot_reload_layout(asset_loader if asset_loader != null else loader)


func _reset_layout_root() -> void:
	if _layout_root != null and is_instance_valid(_layout_root):
		for ln in _json_lanterns:
			if is_instance_valid(ln):
				for ch in ln.get_children():
					if ch is OmniLight3D:
						lantern_lights.erase(ch)
		_json_lanterns.clear()
		_layout_root.queue_free()
		_layout_root = null

	_layout_root = Node3D.new()
	_layout_root.name = "LayoutRoot"
	world_root.add_child(_layout_root)


func _spawn_layout_building(b: Dictionary) -> bool:
	var bid := str(b.get("id", "Building"))
	var glb := str(b.get("glb", ""))
	if glb.is_empty():
		return false
	var p_arr: Array = b.get("pos", [0.0, 0.0])
	var px := float(p_arr[0])
	var pz := float(p_arr[1])
	var py: float = TerrainMath.sample_ground_y(px, pz) + float(b.get("y_offset", 0.0))
	var yaw := float(b.get("yaw", 0.0))
	var sc := float(b.get("scale", 1.0))

	var node: Node3D = loader.instantiate_glb(glb)
	node.name = bid
	node.position = Vector3(px, py, pz)
	node.rotation_degrees = Vector3(0.0, yaw, 0.0)
	node.scale = Vector3.ONE * sc

	var no_col: bool = (b.get("no_collider", false) == true)
	if not no_col:
		var col_sz := Vector3(6.0, 5.0, 5.0)
		var cs_arr: Array = b.get("col_size", [])
		if cs_arr.size() == 3:
			col_sz = Vector3(float(cs_arr[0]), float(cs_arr[1]), float(cs_arr[2]))
		loader.ensure_static_collider(node, col_sz, Vector3(0.0, col_sz.y * 0.5, 0.0))

	_layout_root.add_child(node)
	if (b.get("smoke", false) == true):
		var sp_arr: Array = b.get("smoke_pos", [1.6, 7.2, -0.5])
		_add_chimney_smoke(node, Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2])))

	if glb == "village_tavern" and bid == "crooked_loom_tavern":
		_make_hollow_walkin_collider(node, Vector3(9.8, 7.8, 6.8), 2.1, 2.65, 1.0)
	elif glb == "guildhall_bailiff" and bid == "gravensteen_bailiff_hall":
		_make_hollow_walkin_collider(node, Vector3(9.8, 10.8, 7.2), 2.1, 2.65, 1.0)
	elif glb == "bruges_noticeboard":
		_offset_mesh_named(node, "decree", Vector3(0.0, 0.0, 0.032))
	return true


func _spawn_layout_fences_and_lanterns(data: Dictionary) -> void:
	var fence_root := Node3D.new()
	fence_root.name = "LayoutFences"
	_layout_root.add_child(fence_root)
	for fc in data.get("fences", []):
		var p0: Array = fc["p0"]
		var p1: Array = fc["p1"]
		_add_fence_run(
			fence_root,
			Vector2(float(p0[0]), float(p0[1])),
			Vector2(float(p1[0]), float(p1[1])),
			int(fc.get("posts", 4)),
			(fc.get("skip_start", false) == true),
			(fc.get("skip_end", false) == true),
		)

	for lt in data.get("lanterns", []):
		var lx := float(lt[0])
		var lz := float(lt[1])
		var lyaw := float(lt[2])
		var post: Node3D = loader.instantiate_glb("lantern_post")
		post.name = "LanternPost"
		post.position = Vector3(lx, TerrainMath.sample_ground_y(lx, lz), lz)
		post.rotation_degrees = Vector3(0.0, lyaw, 0.0)
		loader.ensure_static_collider(post, Vector3(0.45, 3.2, 0.45), Vector3(0.0, 1.6, 0.0))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.36)
		light.light_energy = 1.85
		light.omni_range = 11.5
		light.omni_attenuation = 1.38
		light.shadow_enabled = false
		light.position = Vector3(0.0, 2.90, -0.72)
		post.add_child(light)
		_layout_root.add_child(post)
		lantern_lights.append(light)
		_json_lanterns.append(post)


func _make_foliage_cfg(data: Dictionary, tree_positions: Array) -> Dictionary:
	return {
		"data": data,
		"tree_positions": tree_positions,
		"half_extent": 134.0,
		"grid_cells": 8,
		"lut_resolution": 96,
		"grass_chunk_size": 28.0,
		"clump_cell_size": 6.4,
		"clumps_per_cell": 1,
		"instances_per_clump": 4,
		"max_grass_instances": 1200,
		"waterline_y": TerrainMath.WATERLINE_Y,
		"exclude_cb": Callable(TerrainMath, "is_foliage_excluded"),
		"water_edge_cb": Callable(TerrainMath, "is_water_edge"),
		"water_surface_cb": Callable(TerrainMath, "is_open_water"),
		"woodland_cb": Callable(TerrainMath, "is_woodland"),
		"wheat_rects": TerrainMath.get_wheat_rects(),
		"seed": 318744,
		"reed_attempts": 1800,
		"reed_cap": 420,
		"lily_cap": 80,
		"woodland_fern_attempts": 600,
		"woodland_fern_cap": 200,
	}


func _build_foliage_groundcover(data: Dictionary, tree_positions: Array) -> void:
	foliage_system.build(world_root, self, _make_foliage_cfg(data, tree_positions))
	_has_foliage_built = true
	if world_env != null:
		set_time_mood(current_mood)


func begin_chunked_layout(asset_loader) -> void:
	if asset_loader != null:
		loader = asset_loader
	_reset_layout_root()
	if not FileAccess.file_exists(LAYOUT_JSON_PATH):
		push_warning("GhentKorenleiBuilder3D: Missing %s" % LAYOUT_JSON_PATH)
		_chunk_state = {"stage": "done"}
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_JSON_PATH))
	if not (parsed is Dictionary):
		push_error("GhentKorenleiBuilder3D: Invalid JSON in %s" % LAYOUT_JSON_PATH)
		_chunk_state = {"stage": "done"}
		return
	var data: Dictionary = parsed
	_chunk_state = {
		"stage": "buildings",
		"data": data,
		"buildings": data.get("buildings", []),
		"b_idx": 0,
		"tree_positions": [],
		"foliage_started": false,
	}


func step_chunked_layout(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _chunk_state.is_empty():
		return true
	var stage: String = str(_chunk_state.get("stage", "done"))
	if stage == "done":
		return true
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	match stage:
		"buildings":
			var blds: Array = _chunk_state["buildings"]
			var idx: int = int(_chunk_state["b_idx"])
			var spawned := 0
			while idx < blds.size():
				_spawn_layout_building(blds[idx] as Dictionary)
				idx += 1
				spawned += 1
				if not sync_flush and spawned >= 2 and (Time.get_ticks_usec() - t0) >= budget_usec:
					break
			_chunk_state["b_idx"] = idx
			if idx >= blds.size():
				_chunk_state["stage"] = "fences_lanterns"
			return false
		"fences_lanterns":
			_spawn_layout_fences_and_lanterns(_chunk_state["data"] as Dictionary)
			_chunk_state["stage"] = "trees"
			return false
		"trees":
			if not bool(_chunk_state.get("tree_pool_started", false)):
				procedural_trees.begin_chunked_variant_pool(loader)
				_chunk_state["tree_pool_started"] = true
			if not procedural_trees.step_chunked_variant_pool(budget_ms, sync_flush):
				return false
			var tree_stats: Dictionary = procedural_trees.spawn_valley_trees_and_bushes(
				_layout_root, _chunk_state["data"] as Dictionary, self, false
			)
			_chunk_state["tree_positions"] = tree_stats.get("tree_positions", [])
			_chunk_state["stage"] = "foliage"
			return false
		"foliage":
			if not bool(_chunk_state.get("foliage_started", false)):
				foliage_system.begin_chunked_build(
					world_root,
					self,
					_make_foliage_cfg(_chunk_state["data"] as Dictionary, _chunk_state["tree_positions"] as Array)
				)
				_chunk_state["foliage_started"] = true
			var f_done: bool = foliage_system.step_chunked_build(budget_ms, sync_flush)
			if not f_done:
				return false
			_has_foliage_built = true
			if world_env != null:
				set_time_mood(current_mood)
			_chunk_state.clear()
			return true
	return true


func hot_reload_layout(asset_loader) -> int:
	if asset_loader != null:
		loader = asset_loader
	_reset_layout_root()

	if not FileAccess.file_exists(LAYOUT_JSON_PATH):
		push_warning("GhentKorenleiBuilder3D: Missing %s" % LAYOUT_JSON_PATH)
		return 0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_JSON_PATH))
	if not (parsed is Dictionary):
		push_error("GhentKorenleiBuilder3D: Invalid JSON in %s" % LAYOUT_JSON_PATH)
		return 0
	var data: Dictionary = parsed
	var count := 0
	for b in data.get("buildings", []):
		if _spawn_layout_building(b as Dictionary):
			count += 1

	_spawn_layout_fences_and_lanterns(data)
	var tree_stats: Dictionary = procedural_trees.spawn_valley_trees_and_bushes(_layout_root, data, self, false)
	var tree_positions: Array = tree_stats.get("tree_positions", [])
	_build_foliage_groundcover(data, tree_positions)
	return count


func set_toll_chain_broken(broken: bool) -> void:
	_chain_broken = broken
	if broken:
		if toll_winch_wheel != null and is_instance_valid(toll_winch_wheel):
			toll_winch_wheel.rotation.x += PI * 0.8


func set_silk_coffer_opened(opened: bool) -> void:
	_coffer_opened = opened
	if silk_coffer_lid != null and is_instance_valid(silk_coffer_lid):
		silk_coffer_lid.rotation_degrees = Vector3(-92.0 if opened else 0.0, 0.0, 0.0)


func set_culvert_grate_open(opened: bool) -> void:
	if culvert_grate_node != null and is_instance_valid(culvert_grate_node):
		culvert_grate_node.visible = not opened


func step_environment(delta: float, player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float) -> void:
	_elapsed += delta
	if _chain_broken and _chain_drop_t < 1.0:
		_chain_drop_t = minf(1.0, _chain_drop_t + delta * 1.15)
		if toll_chain_node != null and is_instance_valid(toll_chain_node):
			toll_chain_node.position.y = lerpf(0.0, -2.55, _chain_drop_t)
		if toll_winch_wheel != null and is_instance_valid(toll_winch_wheel):
			toll_winch_wheel.rotation.x += delta * 5.2

	if smuggler_barge_node != null and is_instance_valid(smuggler_barge_node):
		var drift_z: float = lerpf(-46.0, -39.5, _chain_drop_t)
		smuggler_barge_node.position.z = drift_z
		smuggler_barge_node.position.y = TerrainMath.WATERLINE_Y + 0.08 + sin(_elapsed * 1.25) * 0.028
		smuggler_barge_node.rotation.z = sin(_elapsed * 0.92) * 0.020

	if korenlei_barge_node != null and is_instance_valid(korenlei_barge_node):
		korenlei_barge_node.position.y = TerrainMath.WATERLINE_Y + 0.08 + cos(_elapsed * 1.18 + 0.6) * 0.026
		korenlei_barge_node.rotation.z = cos(_elapsed * 0.85 + 0.3) * 0.018

	if _coffer_light != null and is_instance_valid(_coffer_light):
		_coffer_light.light_energy = (0.4 if _coffer_opened else (1.9 + sin(_elapsed * 2.8) * 0.35))

	if _has_foliage_built and foliage_system != null:
		foliage_system.update_actors(player_pos, dragon_pos, dragon_scale)


func update_water_swimmer(pos: Vector3, vel: Vector3, in_water: bool, splash_pulse: float = 0.0) -> void:
	if water_shader_mat == null:
		return
	water_shader_mat.set_shader_parameter("swimmer_pos", pos)
	water_shader_mat.set_shader_parameter("swimmer_vel", Vector2(vel.x, vel.z))
	water_shader_mat.set_shader_parameter("swimmer_in_water", 1.0 if in_water else 0.0)
	water_shader_mat.set_shader_parameter("swimmer_splash_t", clampf(splash_pulse, 0.0, 1.0))


func set_time_mood(mood: String) -> void:
	current_mood = mood
	if golden_env != null:
		golden_env.apply_mood(mood)
		current_mood = golden_env.current_mood
	var energy := 2.15
	if current_mood == "sunset":
		energy = 3.05
	elif current_mood == "night":
		energy = 4.65
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


func apply_macro_canopy_ao(tree_positions: Array, world_min := Vector2(-140.0, -140.0), world_size := Vector2(280.0, 280.0)) -> void:
	if terrain_splat_mat == null or tree_positions.is_empty():
		return
	const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")
	var ao_tex := TerrainSamplerScript.bake_canopy_ao_map(tree_positions, world_min, world_size, 96, 4.8)
	terrain_splat_mat.set_shader_parameter("tex_canopy_ao", ao_tex)
	terrain_splat_mat.set_shader_parameter("canopy_ao_bounds", Vector4(
		world_min.x, world_min.y, 1.0 / maxf(world_size.x, 0.001), 1.0 / maxf(world_size.y, 0.001)
	))
	terrain_splat_mat.set_shader_parameter("use_canopy_ao", true)


# ---------------------------------------------------------------------------
# Forward+ GoldenHourEnvironment
# ---------------------------------------------------------------------------

func _setup_environment() -> void:
	golden_env = GoldenHourEnvScript.new()
	golden_env.build(world_root)
	world_env = golden_env.world_env
	sky_mat = golden_env.sky_mat
	sun_light = golden_env.sun_light


# ---------------------------------------------------------------------------
# 96x96 Flemish City Cobble / Stone / Grass / Dirt Terrain Mesh
# ---------------------------------------------------------------------------

func _build_terrain() -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := 142.0
	var nx := 96
	var nz := 96

	var grid: Array = []
	for iz in range(nz + 1):
		var tz := float(iz) / float(nz)
		var z := lerpf(-half, half, tz)
		var row: Array = []
		for ix in range(nx + 1):
			var tx := float(ix) / float(nx)
			var x := lerpf(-half, half, tx)
			var y := TerrainMath.sample_ground_y(x, z)
			var nrm := TerrainMath.sample_ground_normal(x, z, 0.75)

			var c_dist := TerrainMath.cobble_signed_dist(x, z)
			var r_dist := TerrainMath.road_signed_dist(x, z)
			var riv_d := TerrainMath.leie_signed_dist(x, z)
			var moat_d := TerrainMath.moat_signed_dist(x, z)

			var c_fade := 1.0
			if x > 86.0 and absf(z - 4.0) < 12.0:
				c_fade = 1.0 - smoothstep(88.0, 102.0, x)
			var w_cobble := (1.0 - smoothstep(-0.5, 1.2, c_dist)) * c_fade
			var w_road := (1.0 - smoothstep(-0.4, 1.6, r_dist)) * (1.0 - w_cobble * 0.85)
			var w_mud := (1.0 - smoothstep(-1.0, 2.5, minf(riv_d, moat_d))) * 0.85
			var w_dirt := clampf(maxf(w_road, w_mud), 0.0, 1.0)
			var w_rock := 1.0 - smoothstep(0.70, 0.84, nrm.y)
			row.append([Vector3(x, y, z), Vector2(tx, tz), nrm, Color(w_cobble, w_dirt, 0.0, w_rock)])
		grid.append(row)

	for iz in range(nz):
		for ix in range(nx):
			var a = grid[iz][ix]
			var b = grid[iz][ix + 1]
			var c = grid[iz + 1][ix + 1]
			var d = grid[iz + 1][ix]
			for v in [a, b, c, a, c, d]:
				st.set_normal(v[2])
				st.set_color(v[3])
				st.set_uv(v[1])
				st.add_vertex(v[0])

	st.generate_tangents()
	terrain_splat_mat = _make_ghent_terrain_shader()

	var mi := MeshInstance3D.new()
	mi.name = "GhentTerrainVisual"
	mi.mesh = st.commit()
	mi.material_override = terrain_splat_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(mi)
	mi.create_trimesh_collision()


func _make_ghent_terrain_shader() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D tex_cobble_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_canopy_ao : filter_linear, repeat_disable;
uniform bool use_canopy_ao = false;
uniform vec4 canopy_ao_bounds = vec4(-140.0, -140.0, 0.003571, 0.003571);
uniform float canopy_ao_strength = 0.78;

varying vec3 v_wp;
varying vec3 v_wn;
varying vec4 v_splat;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.56 + vnoise(p * 2.13 + 5.7) * 0.29 + vnoise(p * 4.41 + 17.2) * 0.15;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_splat = COLOR;
}

void fragment() {
	vec2 wp = v_wp.xz;
	float n_macro = fbm(wp * 0.065);
	float n_edge = (fbm(wp * 0.28) - 0.5) * 0.36;

	float w_cobble = clamp(v_splat.r + n_edge * 0.26 * v_splat.r, 0.0, 1.0);
	float w_dirt = clamp(v_splat.g + n_edge * 0.36 * v_splat.g, 0.0, 1.0);
	float slope_rock = 1.0 - smoothstep(0.70, 0.84, v_wn.y);
	float w_rock = clamp(max(v_splat.a, slope_rock), 0.0, 1.0);

	// Crisp blue-grey Ghent bluestone & sandstone cobbles with macro dirt/wear & distance anti-moire
	float cam_d = length(v_wp - CAMERA_POSITION_WORLD);
	float c_nrm_str = mix(1.05, 0.30, smoothstep(16.0, 55.0, cam_d));
	vec2 uv_c = wp * 0.28;
	vec3 c_alb = texture(tex_cobble_alb, uv_c).rgb;
	vec3 c_nrm_raw = texture(tex_cobble_nrm, uv_c).rgb;
	vec3 c_nrm = mix(vec3(0.5, 0.5, 1.0), c_nrm_raw, c_nrm_str);
	float c_luma = dot(c_alb, vec3(0.299, 0.587, 0.114));
	float c_var = h21(floor(wp * 2.1));
	c_alb = mix(vec3(c_luma), c_alb, 0.38) * mix(vec3(1.06, 1.04, 1.02), vec3(1.32, 1.24, 1.12), fbm(wp * 0.36));
	c_alb *= mix(vec3(0.86, 0.88, 0.94), vec3(1.06, 0.98, 0.90), c_var);
	float c_wear_a = fbm(wp * 0.085);
	float c_wear_b = fbm(wp * 0.22 + vec2(11.3, 6.7));
	float c_wear = smoothstep(0.32, 0.72, c_wear_a * 0.65 + c_wear_b * 0.35);
	c_alb = mix(c_alb, c_alb * vec3(0.80, 0.76, 0.69) + vec3(0.055, 0.048, 0.036), c_wear * 0.36);
	float c_far = smoothstep(26.0, 72.0, cam_d);
	float c_far_luma = dot(c_alb, vec3(0.299, 0.587, 0.114));
	c_alb = mix(c_alb, vec3(c_far_luma) * vec3(1.03, 0.99, 0.93), c_far * 0.44);

	// Damp river mud & packed dirt lanes
	vec2 uv_d = wp * 0.26;
	vec3 d_alb = texture(tex_dirt_alb, uv_d).rgb;
	vec3 d_nrm = texture(tex_dirt_nrm, uv_d).rgb;
	float damp_bank = 1.0 - smoothstep(-0.46, 0.62, v_wp.y);
	d_alb = mix(d_alb, vec3(0.18, 0.23, 0.15), damp_bank * 0.52);

	// Park & moat-bank grass
	vec2 uv_g = wp * 0.20;
	vec3 g_alb = texture(tex_grass_alb, uv_g).rgb * (0.90 + n_macro * 0.20);
	vec3 g_nrm = texture(tex_grass_nrm, uv_g).rgb;

	// Dark Belgian limestone embankment rock
	vec3 tw = pow(abs(v_wn), vec3(5.0));
	tw /= max(tw.x + tw.y + tw.z, 0.0001);
	vec3 r_alb = texture(tex_rock_alb, vec2(v_wp.z, v_wp.y) * 0.28).rgb * tw.x
		+ texture(tex_rock_alb, wp * 0.28).rgb * tw.y
		+ texture(tex_rock_alb, vec2(v_wp.x, v_wp.y) * 0.28).rgb * tw.z;
	vec3 r_nrm = texture(tex_rock_nrm, vec2(v_wp.z, v_wp.y) * 0.28).rgb * tw.x
		+ texture(tex_rock_nrm, wp * 0.28).rgb * tw.y
		+ texture(tex_rock_nrm, vec2(v_wp.x, v_wp.y) * 0.28).rgb * tw.z;
	r_alb *= vec3(0.68, 0.70, 0.72);

	vec3 alb = g_alb;
	vec3 nrm = g_nrm;
	float rough = 0.93;
	float spec = 0.10;

	alb = mix(alb, d_alb, w_dirt * 0.90);
	nrm = mix(nrm, d_nrm, w_dirt);
	rough = mix(rough, 0.92, w_dirt);

	alb = mix(alb, c_alb, w_cobble);
	nrm = mix(nrm, c_nrm, w_cobble);
	rough = mix(rough, 0.86, w_cobble);
	spec = mix(spec, 0.16, w_cobble);

	alb = mix(alb, r_alb, w_rock);
	nrm = mix(nrm, r_nrm, w_rock);
	rough = mix(rough, 0.91, w_rock);
	spec = mix(spec, 0.12, w_rock);

	if (use_canopy_ao) {
		vec2 ao_uv = clamp((wp - canopy_ao_bounds.xy) * canopy_ao_bounds.zw, vec2(0.001), vec2(0.999));
		float ao = texture(tex_canopy_ao, ao_uv).r;
		alb *= mix(1.0, ao, canopy_ao_strength * (1.0 - w_cobble * 0.65));
	}

	ALBEDO = alb;
	NORMAL_MAP = normalize(nrm);
	float c_depth_fade = mix(1.05, 0.30, smoothstep(16.0, 55.0, cam_d));
	NORMAL_MAP_DEPTH = mix(0.85, mix(c_depth_fade, 1.15, w_rock), max(w_cobble, w_rock));
	ROUGHNESS = max(rough, 0.86);
	SPECULAR = spec;
	METALLIC = 0.0;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	var t_ca: Texture2D = loader.load_texture("cobble_stone_albedo.png")
	var t_cn: Texture2D = loader.load_texture("cobble_stone_normal.png")
	var t_da: Texture2D = loader.load_texture("dirt_path_albedo.png")
	var t_dn: Texture2D = loader.load_texture("dirt_path_normal.png")
	var t_ga: Texture2D = loader.load_texture("grass_meadow_albedo.png")
	var t_gn: Texture2D = loader.load_texture("grass_meadow_normal.png")
	var t_ra: Texture2D = loader.load_texture("stone_masonry_albedo.png")
	var t_rn: Texture2D = loader.load_texture("stone_masonry_normal.png")
	if t_ca: smat.set_shader_parameter("tex_cobble_alb", t_ca)
	if t_cn: smat.set_shader_parameter("tex_cobble_nrm", t_cn)
	if t_da: smat.set_shader_parameter("tex_dirt_alb", t_da)
	if t_dn: smat.set_shader_parameter("tex_dirt_nrm", t_dn)
	if t_ga: smat.set_shader_parameter("tex_grass_alb", t_ga)
	if t_gn: smat.set_shader_parameter("tex_grass_nrm", t_gn)
	if t_ra: smat.set_shader_parameter("tex_rock_alb", t_ra)
	if t_rn: smat.set_shader_parameter("tex_rock_nrm", t_rn)
	return smat


# ---------------------------------------------------------------------------
# Horizon Ring (Square-to-Circle Flemish Meadow & City Spires, r = 144..440m)
# ---------------------------------------------------------------------------

func _build_horizon_ring() -> void:
	var horizon := Node3D.new()
	horizon.name = "FlandersHorizonRing"
	world_root.add_child(horizon)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 14
	var segs := 72
	var inner_half := 141.5
	var r_outer := 440.0
	var eps := 1.5

	var pts: Array = []
	for ri in range(rings + 1):
		var rt := float(ri) / float(rings)
		var row: Array = []
		for si in range(segs):
			var ang := (float(si) / float(segs)) * TAU
			var dx := cos(ang)
			var dz := sin(ang)
			var sq_scale := inner_half / maxf(absf(dx), absf(dz))
			var sx := dx * sq_scale
			var sz := dz * sq_scale
			var ox := dx * r_outer
			var oz := dz * r_outer
			var blend := rt * rt * 0.45 + rt * 0.55
			var x := lerpf(sx, ox, blend)
			var z := lerpf(sz, oz, blend)
			var y := TerrainMath.sample_horizon_hill_y(x, z)
			var hl := TerrainMath.sample_horizon_hill_y(x - eps, z)
			var hr := TerrainMath.sample_horizon_hill_y(x + eps, z)
			var hd := TerrainMath.sample_horizon_hill_y(x, z - eps)
			var hu := TerrainMath.sample_horizon_hill_y(x, z + eps)
			var nrm := Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()
			var patch := 0.5 + 0.5 * sin(x * 0.025 + z * 0.020)
			var col := Color(0.50, 0.60, 0.40).lerp(Color(0.68, 0.64, 0.44), patch)
			row.append([Vector3(x, y, z), Vector2(x * 0.04, z * 0.04), col, nrm])
		pts.append(row)

	for ri in range(rings):
		for si in range(segs):
			var sn := (si + 1) % segs
			var a = pts[ri][si]
			var b = pts[ri][sn]
			var c = pts[ri + 1][sn]
			var d = pts[ri + 1][si]
			for tv in [a, c, b, a, d, c]:
				st.set_normal(tv[3])
				st.set_color(tv[2])
				st.set_uv(tv[1])
				st.add_vertex(tv[0])

	st.generate_tangents()
	var hills := MeshInstance3D.new()
	hills.name = "RollingFlandersHills"
	hills.mesh = st.commit()
	var hills_mat: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(1.0, 1.0, 1.0), 0.94, 0.35)
	hills_mat.vertex_color_use_as_albedo = true
	hills_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hills.material_override = hills_mat
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.add_child(hills)

	# Distant Ghent skyline spires (Belfry & abbey towers)
	var spires := [
		[Vector2(88.0, -210.0), 1.65, 18.0],
		[Vector2(-180.0, -165.0), 1.35, 42.0],
		[Vector2(215.0, 110.0), 1.25, -24.0],
	]
	for i in range(spires.size()):
		var sp_pos: Vector2 = spires[i][0]
		var spire: Node3D = loader.instantiate_glb("distant_church_spire")
		spire.name = "HorizonSpire_%d" % i
		spire.position = Vector3(sp_pos.x, TerrainMath.sample_horizon_hill_y(sp_pos.x, sp_pos.y) - 1.2, sp_pos.y)
		spire.rotation_degrees = Vector3(0.0, float(spires[i][2]), 0.0)
		spire.scale = Vector3.ONE * float(spires[i][1])
		horizon.add_child(spire)
		for desc in spire.find_children("*", "MeshInstance3D", true, false):
			desc.set_meta("zfight_ignore", true)

	procedural_trees.spawn_horizon_forest(horizon, self, 152.0, 320.0, {
		"seed": 771122,
		"grove_count": 20,
		"inner_radius": 152.0,
		"outer_radius": 320.0,
		"hard_inner": 148.0,
		"hard_outer": 340.0,
		"sample_ground_cb": Callable(TerrainMath, "sample_horizon_hill_y"),
		"exclude_cb": func(tx: float, tz: float) -> bool: return TerrainMath.leie_signed_dist(tx, tz) < 12.0,
	})


# ---------------------------------------------------------------------------
# Shimmering River Leie & Gravensteen Moat Water
# ---------------------------------------------------------------------------

func _build_water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -88.0
	var x1 := 24.0
	var z0 := -142.0
	var z1 := 142.0
	var nx := 56
	var nz := 96
	var dx := (x1 - x0) / float(nx)
	var dz := (z1 - z0) / float(nz)
	var wy := TerrainMath.WATERLINE_Y

	for iz in range(nz):
		var za := z0 + float(iz) * dz
		var zb := za + dz
		var zc := (za + zb) * 0.5
		for ix in range(nx):
			var xa := x0 + float(ix) * dx
			var xb := xa + dx
			var xc := (xa + xb) * 0.5
			if TerrainMath.leie_signed_dist(xc, zc) > 4.5 and TerrainMath.moat_signed_dist(xc, zc) > 4.0:
				continue
			var p0 := Vector3(xa, wy, za)
			var p1 := Vector3(xb, wy, za)
			var p2 := Vector3(xb, wy, zb)
			var p3 := Vector3(xa, wy, zb)
			for v in [
				[p0, Vector2(0.0, 0.0)], [p1, Vector2(1.0, 0.0)], [p2, Vector2(1.0, 1.0)],
				[p0, Vector2(0.0, 0.0)], [p2, Vector2(1.0, 1.0)], [p3, Vector2(0.0, 1.0)],
			]:
				st.set_normal(Vector3.UP)
				st.set_uv(v[1])
				st.add_vertex(v[0])

	st.generate_tangents()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow_col : source_color = vec3(0.055, 0.138, 0.128);
uniform vec3 mid_col : source_color = vec3(0.022, 0.078, 0.095);
uniform vec3 deep_col : source_color = vec3(0.010, 0.042, 0.062);
uniform vec3 sky_warm_col : source_color = vec3(0.56, 0.42, 0.26);
uniform vec3 foam_col : source_color = vec3(0.76, 0.72, 0.62);

uniform vec3 swimmer_pos = vec3(0.0, -99.0, 0.0);
uniform vec2 swimmer_vel = vec2(0.0, 0.0);
uniform float swimmer_in_water = 0.0;
uniform float swimmer_splash_t = 0.0;

varying vec3 v_wp;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float snoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float wave_h(vec2 p, float t) {
	// Downstream River Leie flow (+Z) with rotated multi-octave ripples to prevent parallel banding
	vec2 p1 = vec2(p.x * 0.96 + p.y * 0.28, -p.x * 0.28 + p.y * 0.96);
	vec2 p2 = vec2(p.x * 0.96 - p.y * 0.28, p.x * 0.28 + p.y * 0.96);
	float w1 = snoise(p1 * vec2(1.45, 0.56) - vec2(0.0, t * 1.05));
	float w2 = snoise(p2 * vec2(2.60, 0.95) + vec2(t * 0.12, -t * 1.55) + 11.7);
	float w3 = snoise(p * vec2(4.20, 1.40) - vec2(t * 0.08, t * 2.05) + 29.1);
	return w1 * 0.50 + w2 * 0.32 + w3 * 0.18;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * 0.92;
	vec2 p = v_wp.xz;

	float raw_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	vp.xyz /= max(vp.w, 0.0001);
	vec4 w_behind = INV_VIEW_MATRIX * vec4(vp.xyz, 1.0);
	float water_depth = clamp(v_wp.y - w_behind.y, 0.0, 4.0);

	float eps = 0.16;
	float h0 = wave_h(p, t);
	float nx = (h0 - wave_h(p + vec2(eps, 0.0), t)) * 0.42;
	float nz = (h0 - wave_h(p + vec2(0.0, eps), t)) * 0.38;

	// Organic flowing River Leie downstream current glints & foam ribbons
	float s1 = snoise(p * vec2(1.15, 0.34) - vec2(0.0, t * 1.25));
	float s2 = snoise(p * vec2(2.35, 0.62) - vec2(0.0, t * 1.85) + 17.4);
	float current_ribbon = smoothstep(0.68, 0.92, s1 * 0.58 + s2 * 0.42) * smoothstep(0.10, 0.55, water_depth);

	float wake_foam = 0.0;
	if (swimmer_in_water > 0.01) {
		vec2 d_sw = p - swimmer_pos.xz;
		float r_sw = length(d_sw);
		if (r_sw < 7.0) {
			vec2 rdir = d_sw / max(r_sw, 0.001);
			float ring = sin(r_sw * 8.0 - TIME * 5.6) * exp(-r_sw * 0.72) * swimmer_in_water;
			nx += rdir.x * ring * 0.38;
			nz += rdir.y * ring * 0.38;
			wake_foam = smoothstep(1.25, 0.22, r_sw) * 0.52 * swimmer_in_water;
		}
	}

	float depth_t = clamp(water_depth / 1.5, 0.0, 1.0);
	vec3 col = mix(shallow_col, mid_col, smoothstep(0.08, 0.42, depth_t));
	col = mix(col, deep_col, smoothstep(0.42, 0.90, depth_t));
	col += vec3(0.032, 0.050, 0.050) * current_ribbon;

	vec3 vn = normalize(NORMAL + TANGENT * nx + BINORMAL * nz);
	float fresnel = pow(1.0 - clamp(dot(vn, normalize(VIEW)), 0.0, 1.0), 3.6);
	col = mix(col, sky_warm_col, clamp(fresnel * 0.36, 0.0, 0.32));

	float shore_foam = (1.0 - smoothstep(0.02, 0.22, water_depth)) * smoothstep(0.52, 0.84, h0);
	float total_foam = clamp(max(max(shore_foam * 0.60, wake_foam), current_ribbon * 0.16), 0.0, 0.86);
	col = mix(col, foam_col, total_foam);

	ALBEDO = col;
	NORMAL = vn;
	ROUGHNESS = 0.22;
	SPECULAR = 0.28;
	METALLIC = 0.0;
	ALPHA = clamp(mix(0.86, 0.97, smoothstep(0.0, 0.26, water_depth)), 0.0, 1.0);
}
"""
	water_shader_mat = ShaderMaterial.new()
	water_shader_mat.shader = sh
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "RiverLeieAndMoatWater"
	water_mesh.mesh = st.commit()
	water_mesh.material_override = water_shader_mat
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(water_mesh)


# ---------------------------------------------------------------------------
# Perimeter Bounds (+-136m)
# ---------------------------------------------------------------------------

func _build_perimeter_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	world_root.add_child(bounds)
	var b := 136.0
	var walls := [
		[Vector3(b * 2.0 + 4.0, 18.0, 2.0), Vector3(0.0, 8.0, -b)],
		[Vector3(b * 2.0 + 4.0, 18.0, 2.0), Vector3(0.0, 8.0, b)],
		[Vector3(2.0, 18.0, b * 2.0 + 4.0), Vector3(-b, 8.0, 0.0)],
		[Vector3(2.0, 18.0, b * 2.0 + 4.0), Vector3(b, 8.0, 0.0)],
	]
	for w in walls:
		_add_col_box(bounds, w[0], w[1])


# ---------------------------------------------------------------------------
# Stepped Limestone Korenlei & Graslei Quay Embankment Walls + Bollards
# ---------------------------------------------------------------------------

func _build_quay_embankment_walls(parent: Node3D) -> void:
	var quays := Node3D.new()
	quays.name = "QuayEmbankmentWalls"
	parent.add_child(quays)

	var mat_wall := _make_pbr_triplanar("stone_masonry", Color(0.64, 0.63, 0.60), 0.34, 0.90, 0.90)
	var mat_cap := _make_pbr_triplanar("stone_masonry", Color(0.80, 0.77, 0.70), 0.38, 0.87, 0.78)
	var mat_bollard := _make_pbr_triplanar("stone_masonry", Color(0.42, 0.42, 0.44), 0.55, 0.89, 0.85)

	var seg_len := 8.0
	var z_start := -76.0
	var z_end := 76.0
	var z := z_start
	var idx := 0
	while z < z_end:
		var zc := z + seg_len * 0.5
		# Keep Sint-Michielsbrug abutments cleanly clear (z in [-5.0, +5.0])
		if absf(zc) > 6.5:
			var cx0 := TerrainMath.leie_center_x(z)
			var cx1 := TerrainMath.leie_center_x(z + seg_len)
			var cxc := (cx0 + cx1) * 0.5
			var yaw_deg := rad_to_deg(atan2(cx1 - cx0, seg_len))

			# West Quay wall (skip recessed Korenlei barge basin z in [37.5, 54.5])
			if zc < 37.0 or zc > 55.0:
				var wx := cxc - TerrainMath.LEIE_HALF_WIDTH - 0.55
				_add_static_box(quays, "WestQuayWall_%d" % idx, Vector3(1.10, 2.30, seg_len - 0.12),
					Vector3(wx, -0.45, zc), mat_wall, true, Vector3(0.0, yaw_deg, 0.0))
				_add_static_box(quays, "WestQuayCap_%d" % idx, Vector3(1.26, 0.18, seg_len - 0.04),
					Vector3(wx, 0.79, zc), mat_cap, true, Vector3(0.0, yaw_deg, 0.0))
				if idx % 2 == 0:
					_add_static_cyl(quays, "WestBollard_%d" % idx, 0.22, 0.26, 0.68,
						Vector3(wx - 0.15, 1.22, zc), mat_bollard, true)

			# East Quay wall (continuous along Graslei)
			var ex := cxc + TerrainMath.LEIE_HALF_WIDTH + 0.55
			_add_static_box(quays, "EastQuayWall_%d" % idx, Vector3(1.10, 2.30, seg_len - 0.12),
				Vector3(ex, -0.45, zc), mat_wall, true, Vector3(0.0, yaw_deg, 0.0))
			_add_static_box(quays, "EastQuayCap_%d" % idx, Vector3(1.26, 0.18, seg_len - 0.04),
				Vector3(ex, 0.79, zc), mat_cap, true, Vector3(0.0, yaw_deg, 0.0))
			if idx % 2 == 1:
				_add_static_cyl(quays, "EastBollard_%d" % idx, 0.22, 0.26, 0.68,
					Vector3(ex + 0.15, 1.22, zc), mat_bollard, true)
		z += seg_len
		idx += 1

	# West Quay timber barge boarding platform beside the recessed basin (-13.8 .. -15.4)
	var mat_oak := _make_pbr_triplanar("oak_timber", Color(0.72, 0.62, 0.52), 0.48, 0.88, 0.82)
	_add_static_box(quays, "BargeLandingDeck", Vector3(2.8, 0.24, 15.0), Vector3(-14.6, 0.72, 46.0), mat_oak, true)


# ---------------------------------------------------------------------------
# Sint-Michielsbrug — Hero Arched Flemish Stone Bridge (z = 0.0)
# ---------------------------------------------------------------------------

func _build_sint_michielsbrug(parent: Node3D) -> void:
	var br := Node3D.new()
	br.name = "SintMichielsbrug"
	parent.add_child(br)

	var mat_stone := _make_pbr_triplanar("stone_masonry", Color(0.76, 0.72, 0.66), 0.34, 0.90, 0.88)
	var mat_trim := _make_pbr_triplanar("stone_masonry", Color(0.86, 0.82, 0.74), 0.38, 0.87, 0.76)
	var mat_dk := _make_pbr_triplanar("stone_masonry", Color(0.48, 0.47, 0.45), 0.36, 0.91, 0.92)
	var mat_iron := _make_flat_mat("BridgeIron", Color(0.18, 0.18, 0.20), 0.45, 0.72)
	var mat_glow := _make_flat_mat("BridgeLampGlow", Color(1.0, 0.82, 0.44), 0.38, 0.0)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(1.0, 0.74, 0.32)
	mat_glow.emission_energy_multiplier = 2.4

	# 10 smooth sloped deck slabs spanning x = -14.5 .. +14.5 (slope <= 15 deg!)
	var segs := 10
	var x_min := -14.5
	var x_max := 14.5
	var dx := (x_max - x_min) / float(segs)
	for i in range(segs):
		var xa := x_min + float(i) * dx
		var xb := xa + dx
		var xm := (xa + xb) * 0.5
		var ya := TerrainMath.bridge_deck_y(xa)
		var yb := TerrainMath.bridge_deck_y(xb)
		var ym := (ya + yb) * 0.5
		var seg_l := sqrt(dx * dx + (yb - ya) * (yb - ya)) + 0.06
		var pitch_deg := rad_to_deg(atan2(yb - ya, dx))

		# Thick stone deck slab (alternating Z-width & thickness prevents coplanar slab seams)
		var deck_w: float = 7.60 if (i % 2 == 0) else 7.48
		var deck_h: float = 0.72 if (i % 2 == 0) else 0.66
		_add_static_box(br, "BridgeDeck_%d" % i, Vector3(seg_l, deck_h, deck_w),
			Vector3(xm, ym - deck_h * 0.5, 0.0), mat_stone, true, Vector3(0.0, 0.0, pitch_deg))

		# Low carved stone parapets with proud coping cap (clean 0.04m X gaps avoid Z-fighting)
		for sz in [-1.0, 1.0]:
			var pz := float(sz) * 3.56
			var ptag := "N" if sz < 0.0 else "S"
			_add_static_box(br, "BridgeParapet_%s_%d" % [ptag, i], Vector3(dx - 0.05, 1.04, 0.52),
				Vector3(xm, ym + 0.52, pz), mat_trim, true, Vector3(0.0, 0.0, pitch_deg))
			_add_static_box(br, "BridgeCoping_%s_%d" % [ptag, i], Vector3(dx - 0.02, 0.16, 0.66),
				Vector3(xm, ym + 1.12, pz), mat_dk, true, Vector3(0.0, 0.0, pitch_deg))

	# Twin masonry river abutment piers
	for side in [-1.0, 1.0]:
		var px := float(side) * 10.6
		var stag := "W" if side < 0.0 else "E"
		_add_static_box(br, "BridgeAbutment_" + stag, Vector3(3.2, 3.8, 8.2),
			Vector3(px, -0.35, 0.0), mat_dk, true)

	# Flared stone end-piers anchoring all 4 bridge corners cleanly onto the quays
	for sx in [-1.0, 1.0]:
		var px := float(sx) * 14.2
		var ey := TerrainMath.bridge_deck_y(px)
		var xtag := "W" if sx < 0.0 else "E"
		for sz in [-1.0, 1.0]:
			var pz := float(sz) * 3.56
			var ztag := "N" if sz < 0.0 else "S"
			_add_static_box(br, "BridgeEndPier_%s_%s" % [xtag, ztag], Vector3(0.82, 1.38, 0.88),
				Vector3(px, ey + 0.59, pz), mat_trim, true)
			_add_static_box(br, "BridgeEndPierCap_%s_%s" % [xtag, ztag], Vector3(0.96, 0.14, 1.02),
				Vector3(px, ey + 1.35, pz), mat_dk, true)

	# Six heroic wrought-iron bridge lantern standards on carved stone pedestals
	for lx in [-7.2, 0.0, 7.2]:
		var by := TerrainMath.bridge_deck_y(lx)
		for sz in [-1.0, 1.0]:
			var pz := float(sz) * 3.56
			var ltag := "L_%s_%s" % [str(int(lx)), ("N" if sz < 0.0 else "S")]
			_add_static_box(br, "Pedestal_" + ltag, Vector3(0.58, 0.44, 0.58), Vector3(lx, by + 1.38, pz), mat_trim, true)
			_add_static_box(br, "PedestalCap_" + ltag, Vector3(0.68, 0.10, 0.68), Vector3(lx, by + 1.65, pz), mat_dk, true)
			_add_static_cyl(br, "Post_" + ltag, 0.07, 0.10, 2.04, Vector3(lx, by + 2.72, pz), mat_iron, true)
			_add_static_box(br, "Lamp_" + ltag, Vector3(0.28, 0.34, 0.28), Vector3(lx, by + 3.91, pz), mat_glow, true)
			_add_static_box(br, "LampCap_" + ltag, Vector3(0.38, 0.10, 0.38), Vector3(lx, by + 4.13, pz), mat_iron, true)
			if absf(lx) < 0.5:
				var li := OmniLight3D.new()
				li.light_color = Color(1.0, 0.76, 0.38)
				li.light_energy = 2.4
				li.omni_range = 13.0
				li.omni_attenuation = 1.35
				li.position = Vector3(lx, by + 3.88, pz)
				br.add_child(li)
				lantern_lights.append(li)


# ---------------------------------------------------------------------------
# Distant North Leie Multi-Arch Stone Bridge (z = -122m) framing canal exit
# ---------------------------------------------------------------------------

func _build_north_canal_bridge(parent: Node3D) -> void:
	var nbr := Node3D.new()
	nbr.name = "NorthLeieCanalBridge"
	var cx: float = TerrainMath.leie_center_x(-122.0)
	nbr.position = Vector3(cx, 0.0, -122.0)
	parent.add_child(nbr)

	var mat_stone := _make_hd2d_pbr("NorthBrStone", "tex_limestone_ashlar", Color(0.76, 0.72, 0.65), 0.36, 0.90, 0.0, 0.92)
	var mat_trim := _make_hd2d_pbr("NorthBrTrim", "tex_limestone_ashlar", Color(0.84, 0.80, 0.72), 0.42, 0.88, 0.0, 0.80)
	var mat_dk := _make_hd2d_pbr("NorthBrDark", "tex_weir_stone", Color(0.50, 0.49, 0.46), 0.38, 0.92, 0.0, 0.95)
	var mat_arch := _make_hd2d_pbr("NorthBrArch", "tex_weir_stone", Color(0.28, 0.27, 0.26), 0.44, 0.94, 0.0, 0.90)

	# 3-arch medieval stone bridge spanning x in [-18.5 .. +18.5] embedded firmly into both banks
	var segs := 10
	var x_min := -18.5
	var x_max := 18.5
	var dx := (x_max - x_min) / float(segs)
	for i in range(segs):
		var xa := x_min + float(i) * dx
		var xb := xa + dx
		var xm := (xa + xb) * 0.5
		var ta := clampf(absf(xa) / 18.5, 0.0, 1.0)
		var tb := clampf(absf(xb) / 18.5, 0.0, 1.0)
		var ya := lerpf(1.45, 3.15, 0.5 * (1.0 + cos(ta * PI)))
		var yb := lerpf(1.45, 3.15, 0.5 * (1.0 + cos(tb * PI)))
		var ym := (ya + yb) * 0.5
		var seg_l := sqrt(dx * dx + (yb - ya) * (yb - ya)) + 0.08
		var pitch_deg := rad_to_deg(atan2(yb - ya, dx))
		var deck_w: float = 6.26 if (i % 2 == 0) else 6.14
		var deck_h: float = 0.68 if (i % 2 == 0) else 0.62
		_add_static_box(nbr, "NorthBrDeck_%d" % i, Vector3(seg_l, deck_h, deck_w),
			Vector3(xm, ym - deck_h * 0.5, 0.0), mat_stone, true, Vector3(0.0, 0.0, pitch_deg))
		for sz in [-1.0, 1.0]:
			var pz := float(sz) * 2.80
			var ptag := "N" if sz < 0.0 else "S"
			_add_static_box(nbr, "NorthBrParapet_%s_%d" % [ptag, i], Vector3(dx - 0.05, 0.96, 0.48),
				Vector3(xm, ym + 0.48, pz), mat_trim, true, Vector3(0.0, 0.0, pitch_deg))
			_add_static_box(nbr, "NorthBrCoping_%s_%d" % [ptag, i], Vector3(dx - 0.02, 0.16, 0.62),
				Vector3(xm, ym + 1.04, pz), mat_dk, true, Vector3(0.0, 0.0, pitch_deg))

	# Two river cutwater piers creating 3 crisp medieval arch bays
	for sx in [-1.0, 1.0]:
		var px := float(sx) * 5.8
		var stag := "W" if sx < 0.0 else "E"
		_add_static_box(nbr, "NorthBrPier_" + stag, Vector3(2.4, 4.2, 6.8),
			Vector3(px, 0.05, 0.0), mat_dk, true)
		_add_static_cyl(nbr, "NorthBrCutwaterS_" + stag, 1.05, 1.25, 3.44,
			Vector3(px, -0.17, 3.55), mat_stone, true, Vector3(0.0, 45.0, 0.0), 4)
		_add_static_cyl(nbr, "NorthBrCutwaterN_" + stag, 1.05, 1.25, 3.44,
			Vector3(px, -0.17, -3.55), mat_stone, true, Vector3(0.0, 45.0, 0.0), 4)
		_add_static_box(nbr, "NorthBrPierCap_" + stag, Vector3(2.68, 0.24, 7.2),
			Vector3(px, 2.18, 0.0), mat_trim, true)

	# Heavy flanking embankment abutment walls sealing the north canal exit naturally
	for sx in [-1.0, 1.0]:
		var ax := float(sx) * 14.5
		var atag := "W" if sx < 0.0 else "E"
		_add_static_box(nbr, "NorthBrAbutment_" + atag, Vector3(9.4, 4.4, 7.4),
			Vector3(ax, 0.0, 0.0), mat_dk, true)
		# Dark recessed arch face framing outer river bank
		_add_static_box(nbr, "NorthBrArchRing_" + atag, Vector3(1.1, 2.0, 5.2),
			Vector3(float(sx) * 9.5, 0.85, 0.0), mat_arch, true)

	# Subtle recessed dark soffit rib under the center & side arches for deep medieval shadow contrast
	for arch_x in [-11.5, 0.0, 11.5]:
		var arch_y: float = 2.05 if absf(float(arch_x)) < 1.0 else 1.65
		var arch_w: float = 8.4 if absf(float(arch_x)) < 1.0 else 3.2
		_add_static_box(nbr, "NorthBrSoffit_%d" % int(arch_x), Vector3(arch_w, 0.28, 5.6),
			Vector3(float(arch_x), arch_y, 0.0), mat_arch, true)


# ---------------------------------------------------------------------------
# Gravensteen Castle Keep, Moat Drawbridge, Culvert & Silk Vault Coffer
# ---------------------------------------------------------------------------

func _build_gravensteen_castle(parent: Node3D) -> void:
	var castle := Node3D.new()
	castle.name = "GravensteenCastle"
	parent.add_child(castle)

	var c := TerrainMath.GRAVENSTEEN_CENTER
	var half := TerrainMath.GRAVENSTEEN_BAILEY_HALF
	var by := TerrainMath.GRAVENSTEEN_TERRACE_Y

	var mat_stone := _make_pbr_triplanar("stone_masonry", Color(0.50, 0.52, 0.54), 0.34, 0.91, 0.95)
	var mat_trim := _make_pbr_triplanar("stone_masonry", Color(0.68, 0.66, 0.62), 0.38, 0.88, 0.82)
	var mat_revet := _make_pbr_triplanar("stone_masonry", Color(0.42, 0.43, 0.44), 0.40, 0.92, 0.95)
	var mat_slate := _make_pbr_triplanar("roof_slate", Color(0.86, 0.90, 0.98), 0.55, 0.84, 0.90)
	var mat_slit := _make_flat_mat("CastleArrowSlit", Color(0.06, 0.06, 0.07), 0.96, 0.0)
	var mat_oak := _make_pbr_triplanar("oak_timber", Color(0.74, 0.64, 0.54), 0.44, 0.88, 0.82)
	var mat_oak_dk := _make_pbr_triplanar("oak_timber", Color(0.46, 0.38, 0.32), 0.48, 0.90, 0.85)
	var mat_iron := _make_flat_mat("CastleIron", Color(0.18, 0.18, 0.20), 0.44, 0.76)
	var mat_gold := _make_flat_mat("CastleGold", Color(0.84, 0.66, 0.22), 0.34, 0.82)
	var mat_banner := _make_flat_mat("FlemishBanner", Color(0.56, 0.14, 0.14), 0.92, 0.0)

	# Solid bailey retaining foundation skirt descending into moat water
	_add_static_box(castle, "BaileyFoundation", Vector3(half * 2.0 + 0.6, 4.9, half * 2.0 + 0.6),
		Vector3(c.x, 0.30, c.y), mat_stone, true)

	# Four crenellated curtain walls (leaving East Gatehouse doorway at z = c.y, width 4.2m)
	var wh := 6.8
	var wt := 1.8
	# North wall
	_add_static_box(castle, "CurtainNorth", Vector3(half * 2.0 - 3.6, wh, wt),
		Vector3(c.x, by + wh * 0.5, c.y - half + wt * 0.5), mat_stone, true)
	# South wall
	_add_static_box(castle, "CurtainSouth", Vector3(half * 2.0 - 3.6, wh, wt),
		Vector3(c.x, by + wh * 0.5, c.y + half - wt * 0.5), mat_stone, true)
	# West wall
	_add_static_box(castle, "CurtainWest", Vector3(wt, wh, half * 2.0 - 3.6),
		Vector3(c.x - half + wt * 0.5, by + wh * 0.5, c.y), mat_stone, true)
	# East wall split around Gatehouse opening
	var east_x := c.x + half - wt * 0.5
	_add_static_box(castle, "CurtainEastN", Vector3(wt, wh, 10.6),
		Vector3(east_x, by + wh * 0.5, c.y - 7.5), mat_stone, true)
	_add_static_box(castle, "CurtainEastS", Vector3(wt, wh, 10.6),
		Vector3(east_x, by + wh * 0.5, c.y + 7.5), mat_stone, true)
	_add_static_box(castle, "GatehouseLintel", Vector3(wt + 0.54, 2.70, 4.6),
		Vector3(east_x, by + 5.75, c.y), mat_trim, true)
	# Proud limestone gate jamb pillars, stepped arch crown & iron portcullis grate
	for sz in [-1.0, 1.0]:
		var jtag := "N" if sz < 0.0 else "S"
		_add_static_box(castle, "GateJamb_" + jtag, Vector3(wt + 0.62, 4.56, 0.56),
			Vector3(east_x, by + 2.22, c.y + float(sz) * 2.25), mat_trim, true)
	_add_static_box(castle, "GateArchCrown", Vector3(wt + 0.80, 0.42, 5.20),
		Vector3(east_x, by + 7.31, c.y), mat_trim, true)
	_add_static_box(castle, "GateKeystone", Vector3(wt + 0.74, 0.58, 0.68),
		Vector3(east_x, by + 4.72, c.y), mat_stone, true)
	# Suspended portcullis grate (upper half y = by + 2.80..4.48, leaving 2.8m clean clearance!)
	for pi in [-1.44, -0.72, 0.0, 0.72, 1.44]:
		_add_static_box(castle, "PortcullisV_%d" % int((pi + 2.0) * 100), Vector3(0.09, 1.68, 0.09),
			Vector3(east_x, by + 3.64, c.y + pi), mat_iron, true)
	for py_bar in [3.12, 3.92]:
		_add_static_box(castle, "PortcullisH_%d" % int(py_bar * 100), Vector3(0.16, 0.10, 3.84),
			Vector3(east_x, by + py_bar, c.y), mat_iron, true)

	# Merlons along North & South curtain walls
	for side_z in [-1.0, 1.0]:
		var mz := c.y + float(side_z) * (half - wt * 0.5)
		for mx_i in range(-5, 6):
			_add_static_box(castle, "Merlon_%s_%d" % [("N" if side_z < 0.0 else "S"), mx_i + 5],
				Vector3(1.15, 0.95, 1.25), Vector3(c.x + float(mx_i) * 2.35, by + wh + 0.48, mz), mat_trim, true)

	# 4 corner round Flemish watch-turrets with conical slate roofs & outward arrow slits
	var corners := [
		Vector2(c.x - half + 0.8, c.y - half + 0.8),
		Vector2(c.x + half - 0.8, c.y - half + 0.8),
		Vector2(c.x - half + 0.8, c.y + half - 0.8),
		Vector2(c.x + half - 0.8, c.y + half - 0.8),
	]
	for ti in range(corners.size()):
		var cp: Vector2 = corners[ti]
		_add_static_cyl(castle, "TurretBase_%d" % ti, 3.05, 3.25, 4.2, Vector3(cp.x, by - 0.6, cp.y), mat_stone, true, Vector3.ZERO, 14)
		_add_static_cyl(castle, "TurretShaft_%d" % ti, 2.85, 2.95, 8.6, Vector3(cp.x, by + 5.8, cp.y), mat_stone, true, Vector3.ZERO, 14)
		_add_static_cyl(castle, "TurretCollar_%d" % ti, 3.22, 3.05, 0.92, Vector3(cp.x, by + 10.56, cp.y), mat_trim, true, Vector3.ZERO, 14)
		_add_static_cyl(castle, "TurretRoof_%d" % ti, 0.14, 3.45, 4.8, Vector3(cp.x, by + 13.42, cp.y), mat_slate, true, Vector3.ZERO, 14)
		var out_ang := atan2(cp.x - c.x, cp.y - c.y)
		for si in [-1, 0, 1]:
			var sang := out_ang + float(si) * 0.72
			var sdir := Vector2(sin(sang), cos(sang))
			var syaw := rad_to_deg(sang)
			var spos := Vector3(cp.x + sdir.x * 2.94, by + 6.6, cp.y + sdir.y * 2.94)
			var fpos := Vector3(cp.x + sdir.x * 2.97, by + 6.6, cp.y + sdir.y * 2.97)
			_add_static_box(castle, "TurretSlit_%d_%d" % [ti, si + 1], Vector3(0.16, 1.35, 0.08),
				spos, mat_slit, true, Vector3(0.0, syaw, 0.0))
			_add_static_box(castle, "TurretSlitLintel_%d_%d" % [ti, si + 1], Vector3(0.42, 0.15, 0.14),
				Vector3(fpos.x, fpos.y + 0.75, fpos.z), mat_trim, true, Vector3(0.0, syaw, 0.0))
			_add_static_box(castle, "TurretSlitSill_%d_%d" % [ti, si + 1], Vector3(0.42, 0.14, 0.14),
				Vector3(fpos.x, fpos.y - 0.745, fpos.z), mat_trim, true, Vector3(0.0, syaw, 0.0))

	# Towering Central Donjon Keep (shifted West to (-64.5, -54.0) so bailey (-56, -56) stays open!)
	var kx := c.x - 8.5
	var kz := c.y
	_add_static_box(castle, "DonjonPlinth", Vector3(8.6, 1.4, 11.4), Vector3(kx, by + 0.70, kz), mat_trim, true)
	_add_static_box(castle, "DonjonShaft", Vector3(8.0, 14.0, 10.8), Vector3(kx, by + 8.40, kz), mat_stone, true)
	_add_static_box(castle, "DonjonCornice", Vector3(8.6, 0.85, 11.4), Vector3(kx, by + 15.845, kz), mat_trim, true)
	_add_static_box(castle, "DonjonRoof", Vector3(7.4, 1.8, 10.0), Vector3(kx, by + 17.18, kz), mat_slate, true)
	# Corbelled machicolation brackets strictly below Donjon shaft top (by + 15.40) & cornice bottom (by + 15.42)
	for zo in [-4.5, -3.0, -1.5, 0.0, 1.5, 3.0, 4.5]:
		for sx in [-1.0, 1.0]:
			_add_static_box(castle, "DonjonCorbelX_%s_%d" % [("E" if sx > 0.0 else "W"), int((zo + 5.0) * 10)],
				Vector3(0.38, 0.48, 0.42), Vector3(kx + float(sx) * 4.18, by + 15.11, kz + zo), mat_trim, true)
	for xo in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		for sz in [-1.0, 1.0]:
			_add_static_box(castle, "DonjonCorbelZ_%s_%d" % [("S" if sz > 0.0 else "N"), int((xo + 5.0) * 10)],
				Vector3(0.42, 0.48, 0.38), Vector3(kx + xo, by + 15.11, kz + float(sz) * 5.58), mat_trim, true)
	# Recessed arrow slits on Donjon Keep East, North & South facades
	for sy_off in [7.2, 11.4]:
		for zo in [-2.6, 0.0, 2.6]:
			var st := "%d_%d" % [int(sy_off), int((zo + 4.0) * 10)]
			_add_static_box(castle, "DonjonSlitE_" + st, Vector3(0.08, 1.35, 0.16),
				Vector3(kx + 4.04, by + sy_off, kz + zo), mat_slit, true)
			_add_static_box(castle, "DonjonSlitEL_" + st, Vector3(0.14, 0.15, 0.44),
				Vector3(kx + 4.07, by + sy_off + 0.75, kz + zo), mat_trim, true)
			_add_static_box(castle, "DonjonSlitES_" + st, Vector3(0.14, 0.14, 0.44),
				Vector3(kx + 4.07, by + sy_off - 0.745, kz + zo), mat_trim, true)
		for xo in [-1.8, 1.8]:
			for sz in [-1.0, 1.0]:
				var nstag := "%s_%d_%d" % [("N" if sz < 0.0 else "S"), int(sy_off), int((xo + 4.0) * 10)]
				_add_static_box(castle, "DonjonSlit_" + nstag, Vector3(0.16, 1.35, 0.08),
					Vector3(kx + xo, by + sy_off, kz + float(sz) * 5.44), mat_slit, true)
				_add_static_box(castle, "DonjonSlitL_" + nstag, Vector3(0.44, 0.15, 0.14),
					Vector3(kx + xo, by + sy_off + 0.75, kz + float(sz) * 5.47), mat_trim, true)
				_add_static_box(castle, "DonjonSlitS_" + nstag, Vector3(0.44, 0.14, 0.14),
					Vector3(kx + xo, by + sy_off - 0.745, kz + float(sz) * 5.47), mat_trim, true)
	# Flemish Lion Banner Mast — weathered crimson cloth pennant with woven gold heraldry & billowing fold
	var mat_banner_cloth := _make_pbr_triplanar("oak_timber", Color(0.58, 0.15, 0.14), 1.35, 0.94, 0.45)
	var mat_banner_gold := _make_flat_mat("FlemishBannerGold", Color(0.76, 0.58, 0.20), 0.72, 0.18)
	_add_static_cyl(castle, "DonjonFlagpole", 0.08, 0.12, 4.8, Vector3(kx, by + 20.4, kz), mat_oak_dk, true)
	_add_static_box(castle, "DonjonBannerA", Vector3(0.11, 1.56, 1.30), Vector3(kx + 0.12, by + 21.82, kz + 0.72), mat_banner_cloth, true, Vector3(0.0, 4.0, 0.0))
	_add_static_box(castle, "DonjonBannerB", Vector3(0.09, 1.48, 1.18), Vector3(kx + 0.19, by + 21.76, kz + 1.88), mat_banner_cloth, true, Vector3(0.0, -5.0, 0.0))
	_add_static_box(castle, "DonjonBannerTailTop", Vector3(0.08, 0.52, 0.88), Vector3(kx + 0.14, by + 22.14, kz + 2.78), mat_banner_cloth, true, Vector3(0.0, 6.0, 0.0))
	_add_static_box(castle, "DonjonBannerTailBot", Vector3(0.08, 0.52, 0.88), Vector3(kx + 0.14, by + 21.38, kz + 2.78), mat_banner_cloth, true, Vector3(0.0, 6.0, 0.0))
	_add_static_box(castle, "DonjonBannerStripe", Vector3(0.16, 0.24, 1.16), Vector3(kx + 0.12, by + 21.82, kz + 0.72), mat_banner_gold, true, Vector3(0.0, 4.0, 0.0))
	_add_static_box(castle, "DonjonBannerCrossV", Vector3(0.21, 0.96, 0.22), Vector3(kx + 0.12, by + 21.82, kz + 0.72), mat_banner_gold, true, Vector3(0.0, 4.0, 0.0))

	# Moat outer stone revetment curb lining East & South edges (clean gap at drawbridge!)
	var rv_z := c.y - 22.8
	var rv_i := 0
	while rv_z <= c.y + 22.8:
		if absf(rv_z - c.y) > 3.6:
			_add_static_box(castle, "MoatRevetE_%d" % rv_i, Vector3(0.78, 1.35, 3.52),
				Vector3(c.x + 24.4, 0.50, rv_z), mat_revet, true)
		rv_z += 3.68
		rv_i += 1
	var rv_x := c.x - 22.8
	var rvx_i := 0
	while rv_x <= c.x + 22.8:
		_add_static_box(castle, "MoatRevetS_%d" % rvx_i, Vector3(3.52, 1.35, 0.78),
			Vector3(rv_x, 0.50, c.y + 24.4), mat_revet, true)
		rv_x += 3.68
		rvx_i += 1

	# Continuous Sloped Timber Moat Drawbridge spanning East Moat (x = -39.5 .. -30.5, z = -54.0)
	var db_xa := -39.5
	var db_xb := -30.5
	var db_ya := TerrainMath.drawbridge_deck_y(db_xa)
	var db_yb := TerrainMath.drawbridge_deck_y(db_xb)
	var db_xm := (db_xa + db_xb) * 0.5
	var db_ym := (db_ya + db_yb) * 0.5
	var db_len := sqrt((db_xb - db_xa) * (db_xb - db_xa) + (db_yb - db_ya) * (db_yb - db_ya)) + 0.12
	var db_pitch := rad_to_deg(atan2(db_yb - db_ya, db_xb - db_xa))
	_add_static_box(castle, "DrawbridgeDeck", Vector3(db_len, 0.34, 4.4),
		Vector3(db_xm, db_ym - 0.17, c.y), mat_oak, true, Vector3(0.0, 0.0, db_pitch))
	for sz in [-1.0, 1.0]:
		_add_static_box(castle, "DrawbridgeRail_%s" % ("N" if sz < 0.0 else "S"),
			Vector3(db_len - 0.10, 0.85, 0.18), Vector3(db_xm, db_ym + 0.44, c.y + float(sz) * 2.08), mat_oak_dk, true, Vector3(0.0, 0.0, db_pitch))

	# SE Moat Drainage Culvert at (-44.0, -44.0) for Stage-1 Dragon [V] stealth entry
	var cv := Node3D.new()
	cv.name = "MoatDrainageCulvert"
	cv.position = Vector3(-44.0, by, -44.0)
	castle.add_child(cv)
	_add_static_box(cv, "CulvertFloor", Vector3(2.12, 0.14, 1.24), Vector3(0.0, 0.07, 0.0), mat_stone, true)
	_add_static_box(cv, "CulvertFrameL", Vector3(0.32, 1.52, 0.44), Vector3(-0.78, 0.90, 0.0), mat_trim, true)
	_add_static_box(cv, "CulvertFrameR", Vector3(0.32, 1.52, 0.44), Vector3(0.78, 0.90, 0.0), mat_trim, true)
	_add_static_box(cv, "CulvertLintel", Vector3(2.08, 0.34, 0.52), Vector3(0.0, 1.84, 0.0), mat_trim, true)
	culvert_grate_node = Node3D.new()
	culvert_grate_node.name = "CulvertIronGrate"
	cv.add_child(culvert_grate_node)
	for bi in [-0.42, -0.14, 0.14, 0.42]:
		_add_static_cyl(culvert_grate_node, "GrateBar_%d" % int((bi + 1.0) * 100), 0.045, 0.045, 1.50,
			Vector3(bi, 0.90, 0.0), mat_iron, true, Vector3.ZERO, 6)

	# Toll-Master's Gilded Silk Coffer inside the bailey at (-56.0, -56.0)
	silk_coffer_node = Node3D.new()
	silk_coffer_node.name = "TollMasterSilkCoffer"
	silk_coffer_node.position = Vector3(-56.0, by, -56.0)
	castle.add_child(silk_coffer_node)
	_add_static_box(silk_coffer_node, "CofferPedestal", Vector3(1.90, 0.36, 1.32), Vector3(0.0, 0.18, 0.0), mat_trim, true)
	_add_static_box(silk_coffer_node, "CofferBody", Vector3(1.42, 0.72, 0.88), Vector3(0.0, 0.72, 0.0), mat_oak_dk, true)
	_add_static_box(silk_coffer_node, "CofferBandL", Vector3(0.09, 0.66, 0.96), Vector3(-0.46, 0.72, 0.0), mat_gold, true)
	_add_static_box(silk_coffer_node, "CofferBandR", Vector3(0.09, 0.66, 0.96), Vector3(0.46, 0.72, 0.0), mat_gold, true)
	_add_static_box(silk_coffer_node, "CofferClasp", Vector3(0.20, 0.22, 0.10), Vector3(0.0, 0.78, 0.49), mat_gold, true)

	silk_coffer_lid = Node3D.new()
	silk_coffer_lid.name = "CofferLidPivot"
	silk_coffer_lid.position = Vector3(0.0, 1.08, -0.44)
	silk_coffer_node.add_child(silk_coffer_lid)
	_add_static_box(silk_coffer_lid, "CofferLid", Vector3(1.48, 0.22, 0.94), Vector3(0.0, 0.11, 0.44), mat_oak, true)
	_add_static_box(silk_coffer_lid, "CofferLidGold", Vector3(1.52, 0.08, 0.16), Vector3(0.0, 0.24, 0.44), mat_gold, true)

	_coffer_light = OmniLight3D.new()
	_coffer_light.light_color = Color(1.0, 0.84, 0.42)
	_coffer_light.light_energy = 1.9
	_coffer_light.omni_range = 7.5
	_coffer_light.position = Vector3(0.0, 1.65, 0.2)
	silk_coffer_node.add_child(_coffer_light)


# ---------------------------------------------------------------------------
# Canal Toll-Chain & Winch ((+13.5, -34.0) to (-13.5, -34.0))
# ---------------------------------------------------------------------------

func _build_canal_toll_chain_and_winch(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "CanalTollChainAssembly"
	parent.add_child(root)

	var mat_oak := _make_hd2d_pbr("TollOakPlanks", "tex_oak_planks", Color(0.84, 0.72, 0.58), 0.52, 0.88, 0.0, 0.85)
	var mat_oak_dk := _make_hd2d_pbr("TollDarkTimber", "tex_dark_timber", Color(0.66, 0.56, 0.48), 0.56, 0.90, 0.0, 0.88)
	var mat_canvas := _make_hd2d_pbr("TollWinchCanvas", "tex_woven_canvas", Color(0.76, 0.70, 0.58), 0.65, 0.92, 0.0, 0.75)
	var mat_iron := _make_hd2d_pbr("TollWroughtIron", "tex_wrought_iron", Color(0.38, 0.37, 0.39), 1.15, 0.42, 0.78, 1.05)
	var mat_stone := _make_hd2d_pbr("TollStone", "tex_limestone_ashlar", Color(0.74, 0.70, 0.63), 0.40, 0.90, 0.0, 0.90)

	# East Winch Housing on Graslei Quay (+13.5, -34.0)
	var ey := TerrainMath.sample_ground_y(13.5, -34.0)
	var winch := Node3D.new()
	winch.name = "TollWinchHouse"
	winch.position = Vector3(13.5, ey, -34.0)
	root.add_child(winch)
	_add_static_box(winch, "WinchBase", Vector3(2.2, 0.36, 2.6), Vector3(0.0, 0.18, 0.0), mat_stone, true)
	_add_static_box(winch, "WinchPostN", Vector3(0.28, 1.92, 0.28), Vector3(0.0, 1.32, -0.84), mat_oak_dk, true)
	_add_static_box(winch, "WinchPostS", Vector3(0.28, 1.92, 0.28), Vector3(0.0, 1.32, 0.84), mat_oak_dk, true)
	_add_static_box(winch, "WinchBeamN", Vector3(1.88, 0.18, 0.24), Vector3(0.0, 2.26, -0.84), mat_oak, true)
	_add_static_box(winch, "WinchBeamS", Vector3(1.88, 0.18, 0.24), Vector3(0.0, 2.26, 0.84), mat_oak, true)
	# Pitched timber-framed woven canvas canopy with oak ridge beam
	_add_static_box(winch, "WinchRoofW", Vector3(1.38, 0.12, 2.90), Vector3(-0.60, 2.52, 0.0), mat_canvas, true, Vector3(0.0, 0.0, 22.0))
	_add_static_box(winch, "WinchRoofE", Vector3(1.38, 0.12, 2.86), Vector3(0.60, 2.52, 0.0), mat_canvas, true, Vector3(0.0, 0.0, -22.0))
	_add_static_box(winch, "WinchRoofRidge", Vector3(0.20, 0.16, 2.98), Vector3(0.0, 2.78, 0.0), mat_oak_dk, true)
	_add_static_box(winch, "WinchSideBraceN", Vector3(0.16, 0.90, 0.16), Vector3(-0.42, 1.88, -0.84), mat_oak, true, Vector3(0.0, 0.0, 42.0))
	_add_static_box(winch, "WinchSideBraceS", Vector3(0.16, 0.90, 0.16), Vector3(-0.42, 1.88, 0.84), mat_oak, true, Vector3(0.0, 0.0, 42.0))

	toll_winch_wheel = Node3D.new()
	toll_winch_wheel.name = "WinchCapstan"
	toll_winch_wheel.position = Vector3(0.0, 1.48, 0.0)
	winch.add_child(toll_winch_wheel)
	_add_static_cyl(toll_winch_wheel, "WinchDrum", 0.36, 0.36, 1.48, Vector3.ZERO, mat_iron, true, Vector3(90.0, 0.0, 0.0), 12)
	_add_static_cyl(toll_winch_wheel, "WinchFlangeN", 0.50, 0.50, 0.08, Vector3(0.0, 0.0, -0.68), mat_oak_dk, true, Vector3(90.0, 0.0, 0.0), 12)
	_add_static_cyl(toll_winch_wheel, "WinchFlangeS", 0.50, 0.50, 0.08, Vector3(0.0, 0.0, 0.68), mat_oak_dk, true, Vector3(90.0, 0.0, 0.0), 12)
	_add_static_box(toll_winch_wheel, "WinchSpokeA", Vector3(1.92, 0.11, 0.08), Vector3(0.0, 0.0, 0.80), mat_oak, true)
	_add_static_box(toll_winch_wheel, "WinchSpokeB", Vector3(0.11, 1.92, 0.08), Vector3(0.0, 0.0, 0.90), mat_oak, true)

	# East Quay-Edge Iron Guide Bollard cleanly above cobbles so chain never dips into Graslei ground
	var east_edge_x: float = TerrainMath.leie_center_x(-34.0) + TerrainMath.LEIE_HALF_WIDTH + 1.55
	var eb_y := TerrainMath.sample_ground_y(east_edge_x, -34.0)
	var east_chain_y: float = eb_y + 1.24
	var winch_drum_y: float = ey + 1.48
	_add_static_box(root, "TollEastGuideBase", Vector3(1.10, 0.90, 1.10), Vector3(east_edge_x, eb_y + 0.45, -34.0), mat_stone, true)
	_add_static_cyl(root, "TollEastGuideIron", 0.22, 0.26, 0.62, Vector3(east_edge_x, eb_y + 1.20, -34.0), mat_iron, true, Vector3.ZERO, 10)
	_add_static_cyl(root, "TollEastGuideCap", 0.28, 0.28, 0.10, Vector3(east_edge_x, eb_y + 1.52, -34.0), mat_iron, true, Vector3.ZERO, 10)

	# West Mooring Anchor Pier on Korenlei Quay (-13.5, -34.0)
	var wy := TerrainMath.sample_ground_y(-13.5, -34.0)
	var west_chain_y: float = wy + 1.20
	_add_static_box(root, "TollWestAnchorBase", Vector3(1.45, 0.92, 1.45), Vector3(-13.5, wy + 0.46, -34.0), mat_stone, true)
	_add_static_cyl(root, "TollWestAnchorIron", 0.24, 0.28, 0.68, Vector3(-13.5, wy + 1.22, -34.0), mat_iron, true, Vector3.ZERO, 10)
	_add_static_cyl(root, "TollWestAnchorCap", 0.31, 0.31, 0.10, Vector3(-13.5, wy + 1.58, -34.0), mat_iron, true, Vector3.ZERO, 10)

	# Continuous forged-iron blockade boom & interlocking heavy chain links
	# (Built in exact world Y relative to node y=0 so dropping when broken works seamlessly!)
	toll_chain_node = Node3D.new()
	toll_chain_node.name = "TollChainLinks"
	toll_chain_node.position = Vector3(0.0, 0.0, -34.0)
	root.add_child(toll_chain_node)

	# Span A: Taut inland winch-to-quay-bollard feed chain (strictly >= 1.24m above cobbles!)
	var feed_len: float = 13.5 - east_edge_x
	var feed_steps := 8
	for i in range(feed_steps):
		var t0 := float(i) / float(feed_steps)
		var t1 := float(i + 1) / float(feed_steps)
		var xm := lerpf(east_edge_x, 13.5, (t0 + t1) * 0.5)
		var ym := lerpf(east_chain_y, winch_drum_y, (t0 + t1) * 0.5)
		var slope_f := rad_to_deg(atan2(winch_drum_y - east_chain_y, feed_len))
		var seg_l := (feed_len / float(feed_steps)) * 1.28
		if i % 2 == 0:
			_add_static_box(toll_chain_node, "FeedLink_%d" % i, Vector3(seg_l, 0.24, 0.12), Vector3(xm, ym, 0.0), mat_iron, true, Vector3(0.0, 0.0, slope_f))
		else:
			_add_static_box(toll_chain_node, "FeedLink_%d" % i, Vector3(seg_l, 0.13, 0.24), Vector3(xm, ym, 0.0), mat_iron, true, Vector3(0.0, 0.0, slope_f))

	# Span B: Continuous sagging catenary boom across River Leie (-13.5 -> east_edge_x)
	# Mid-span lowest Y = ~1.35m (1.80m above waterline -0.45m -> ZERO clipping!)
	var span_x0 := -13.5
	var span_x1 := east_edge_x
	var sag_amp := 0.58
	var link_count := 24
	for i in range(link_count):
		var ta := float(i) / float(link_count)
		var tb := float(i + 1) / float(link_count)
		var lx0 := lerpf(span_x0, span_x1, ta)
		var lx1 := lerpf(span_x0, span_x1, tb)
		var ly0 := lerpf(west_chain_y, east_chain_y, ta) - sag_amp * sin(ta * PI)
		var ly1 := lerpf(west_chain_y, east_chain_y, tb) - sag_amp * sin(tb * PI)
		var lxm := (lx0 + lx1) * 0.5
		var lym := (ly0 + ly1) * 0.5
		var seg_dx := lx1 - lx0
		var seg_dy := ly1 - ly0
		var seg_d := sqrt(seg_dx * seg_dx + seg_dy * seg_dy)
		var slope_deg := rad_to_deg(atan2(seg_dy, seg_dx))
		# Continuous core cable rod + overlapping forged-iron chain links (ZERO gaps!)
		_add_static_cyl(toll_chain_node, "ChainCore_%d" % i, 0.065, 0.065, seg_d * 1.12,
			Vector3(lxm, lym, 0.0), mat_iron, true, Vector3(0.0, 0.0, slope_deg - 90.0), 8)
		if i % 2 == 0:
			_add_static_box(toll_chain_node, "ChainLink_%d" % i, Vector3(seg_d * 1.32, 0.30, 0.14),
				Vector3(lxm, lym, 0.0), mat_iron, true, Vector3(0.0, 0.0, slope_deg))
		else:
			_add_static_box(toll_chain_node, "ChainLink_%d" % i, Vector3(seg_d * 1.32, 0.15, 0.30),
				Vector3(lxm, lym, 0.0), mat_iron, true, Vector3(0.0, 0.0, slope_deg))


# ---------------------------------------------------------------------------
# River Barges (Brotherhood Smuggler Barge & Korenlei Ferry Barge)
# ---------------------------------------------------------------------------

func _build_river_barges(parent: Node3D) -> void:
	smuggler_barge_node = _build_river_barge(
		parent, "BrotherhoodSmugglerBarge",
		Vector3(-4.5, TerrainMath.WATERLINE_Y + 0.08, -46.0),
		8.0, 3.2, 10.6, Color(0.24, 0.18, 0.13), Color(0.32, 0.40, 0.34)
	)
	korenlei_barge_node = _build_river_barge(
		parent, "KorenleiFerryBarge",
		Vector3(-10.5, TerrainMath.WATERLINE_Y + 0.08, 46.0),
		0.0, 3.1, 10.2, Color(0.28, 0.20, 0.14), Color(0.62, 0.54, 0.42)
	)


func _build_river_barge(parent: Node3D, bname: String, pos: Vector3, yaw_deg: float, width: float, length: float, hull_col: Color, tarp_col: Color) -> Node3D:
	var barge := Node3D.new()
	barge.name = bname
	barge.position = pos
	barge.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(barge)

	var hull_tint := Color(
		clampf(hull_col.r * 2.25, 0.40, 0.78),
		clampf(hull_col.g * 2.30, 0.36, 0.72),
		clampf(hull_col.b * 2.35, 0.30, 0.62)
	)
	var mat_hull := _make_hd2d_pbr(bname + "_HullOak", "tex_oak_planks", hull_tint, 0.48, 0.89, 0.0, 0.92)
	var mat_deck := _make_hd2d_pbr(bname + "_DeckOak", "tex_oak_planks", Color(0.84, 0.73, 0.60), 0.52, 0.88, 0.0, 0.85)
	var mat_dark := _make_hd2d_pbr(bname + "_DarkTimber", "tex_dark_timber", Color(0.56, 0.46, 0.38), 0.56, 0.90, 0.0, 0.90)
	var mat_iron := _make_hd2d_pbr("BargeWroughtIron", "tex_wrought_iron", Color(0.36, 0.35, 0.37), 1.15, 0.44, 0.76, 1.0)
	var tarp_tex_name := "tex_woven_canvas" if bname.find("Smuggler") != -1 else "tex_sail_canvas"
	var tarp_tint := Color(
		clampf(tarp_col.r * 1.45, 0.38, 0.88),
		clampf(tarp_col.g * 1.45, 0.40, 0.86),
		clampf(tarp_col.b * 1.45, 0.36, 0.80)
	)
	var mat_tarp := _make_hd2d_pbr(bname + "_TarpCanvas", tarp_tex_name, tarp_tint, 0.62, 0.93, 0.0, 0.80)

	_add_static_box(barge, "HullBase", Vector3(width, 0.68, length), Vector3(0.0, 0.22, 0.0), mat_hull, true)
	_add_static_box(barge, "DeckFloor", Vector3(width - 0.60, 0.12, length - 0.88), Vector3(0.0, 0.64, 0.0), mat_deck, true)
	for sx in [-1.0, 1.0]:
		_add_static_box(barge, "Gunwale_%s" % ("L" if sx < 0.0 else "R"), Vector3(0.26, 0.48, length - 0.72),
			Vector3(float(sx) * (width * 0.5 - 0.13), 0.85, 0.0), mat_dark, true)
	for sz in [-1.0, 1.0]:
		var ztag := "F" if sz > 0.0 else "B"
		_add_static_box(barge, "Bulkhead_" + ztag, Vector3(width + 0.10, 0.50, 0.30),
			Vector3(0.0, 0.86, float(sz) * (length * 0.5 - 0.15)), mat_dark, true)
		# Stepped tapered bow & stern prow blocks
		_add_static_box(barge, "ProwInner_" + ztag, Vector3(width * 0.72, 0.62, 0.92),
			Vector3(0.0, 0.25, float(sz) * (length * 0.5 + 0.46)), mat_hull, true)
		_add_static_box(barge, "ProwOuter_" + ztag, Vector3(width * 0.38, 0.54, 0.72),
			Vector3(0.0, 0.31, float(sz) * (length * 0.5 + 1.28)), mat_dark, true)
	# Dark-iron rudder assembly at stern
	var stern_z := -(length * 0.5 + 1.72)
	_add_static_cyl(barge, "RudderPost", 0.07, 0.07, 1.48, Vector3(0.0, 0.54, stern_z), mat_iron, true, Vector3.ZERO, 8)
	_add_static_box(barge, "RudderBlade", Vector3(0.10, 0.76, 0.72), Vector3(0.0, 0.20, stern_z - 0.26), mat_dark, true)
	_add_static_box(barge, "RudderTiller", Vector3(0.10, 0.10, 1.32), Vector3(0.0, 1.30, stern_z + 0.56), mat_dark, true)

	# Pitched timber-framed canvas awning over cargo hold
	var awning_z := -1.1
	var post_x := width * 0.5 - 0.42
	for sx in [-1.0, 1.0]:
		var stag := "L" if sx < 0.0 else "R"
		for pz in [-1.88, 1.88]:
			_add_static_box(barge, "AwningPost_%s_%s" % [stag, ("F" if pz > 0.0 else "B")], Vector3(0.14, 1.28, 0.14),
				Vector3(float(sx) * post_x, 1.34, awning_z + pz), mat_dark, true)
		_add_static_box(barge, "AwningEave_" + stag, Vector3(0.09, 0.12, 4.08),
			Vector3(float(sx) * post_x, 1.98, awning_z), mat_dark, true)
		_add_static_box(barge, "AwningPanel_" + stag, Vector3(width * 0.44, 0.08, 4.18 if sx < 0.0 else 4.14),
			Vector3(float(sx) * (width * 0.22 + 0.015), 2.24, awning_z), mat_tarp, true, Vector3(0.0, 0.0, -float(sx) * 24.0))
	_add_static_box(barge, "AwningRidge", Vector3(0.14, 0.16, 4.30),
		Vector3(0.0, 2.54, awning_z), mat_dark, true)
	_add_static_box(barge, "CargoCrateA", Vector3(0.92, 0.72, 1.08), Vector3(-0.34, 1.06, awning_z - 0.45), mat_deck, true)
	_add_static_box(barge, "CargoCrateB", Vector3(0.76, 0.58, 0.84), Vector3(0.42, 0.99, awning_z + 0.58), mat_dark, true)

	_add_static_cyl(barge, "CargoBarrelA", 0.28, 0.28, 0.84, Vector3(-0.62, 1.12, 2.3), mat_dark, true)
	_add_static_cyl(barge, "CargoBarrelB", 0.28, 0.28, 0.84, Vector3(0.48, 1.12, 2.5), mat_dark, true)
	_add_static_cyl(barge, "BowPost", 0.08, 0.10, 1.18, Vector3(0.0, 1.38, length * 0.44), mat_dark, true)

	var li := OmniLight3D.new()
	li.light_color = Color(1.0, 0.74, 0.36)
	li.light_energy = 2.1
	li.omni_range = 10.5
	li.position = Vector3(0.0, 1.98, length * 0.44)
	barge.add_child(li)
	lantern_lights.append(li)
	return barge


# ---------------------------------------------------------------------------
# Hollow Walk-In Colliders for crooked_loom_tavern & gravensteen_bailiff_hall
# ---------------------------------------------------------------------------

func _make_hollow_walkin_collider(bldg: Node3D, sz: Vector3, door_w: float, door_h: float, door_z_sign: float) -> void:
	var to_strip: Array[Node] = []
	var stack: Array[Node] = [bldg]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is StaticBody3D and cur != bldg:
			to_strip.append(cur)
			continue
		for ch in cur.get_children():
			stack.append(ch)
	for sb in to_strip:
		sb.get_parent().remove_child(sb)
		sb.queue_free()

	var hall := StaticBody3D.new()
	hall.name = "WalkInHollowCollider"
	bldg.add_child(hall)
	var hx := sz.x * 0.5
	var hz := sz.z * 0.5
	var t := 0.35
	var floor_h := 0.54
	_add_col_box(hall, Vector3(sz.x, floor_h, sz.z), Vector3(0.0, floor_h * 0.5, 0.0))
	_add_col_box(hall, Vector3(sz.x, sz.y - 3.6, sz.z), Vector3(0.0, 3.6 + (sz.y - 3.6) * 0.5, 0.0))
	_add_col_box(hall, Vector3(t, 3.6, sz.z), Vector3(-hx + t * 0.5, 1.8, 0.0))
	_add_col_box(hall, Vector3(t, 3.6, sz.z), Vector3(hx - t * 0.5, 1.8, 0.0))
	_add_col_box(hall, Vector3(sz.x, 3.6, t), Vector3(0.0, 1.8, -door_z_sign * (hz - t * 0.5)))
	var jamb_w := maxf(0.4, (sz.x - door_w) * 0.5)
	var front_z := door_z_sign * (hz - t * 0.5)
	_add_col_box(hall, Vector3(jamb_w, 3.6, t), Vector3(-(door_w * 0.5 + jamb_w * 0.5), 1.8, front_z))
	_add_col_box(hall, Vector3(jamb_w, 3.6, t), Vector3((door_w * 0.5 + jamb_w * 0.5), 1.8, front_z))
	var lintel_h := maxf(0.3, 3.6 - (floor_h + door_h))
	_add_col_box(hall, Vector3(door_w, lintel_h, t), Vector3(0.0, floor_h + door_h + lintel_h * 0.5, front_z))


# ---------------------------------------------------------------------------
# 24 Interactive RigidBody3D Physics Props
# ---------------------------------------------------------------------------

func _spawn_physics_props() -> void:
	var raw := [
		# Korenlei West Quay (6)
		["crate", -17.5, 10.0, 12.0, 0.03], ["crate", -17.5, 10.0, 28.0, 0.79],
		["barrel", -18.2, 18.0, 32.0, 0.03], ["keg", -17.2, 33.5, 0.0, 0.03],
		["oil_barrel", -17.8, -16.0, 16.0, 0.03], ["wool_bale", -18.5, 29.0, 10.0, 0.03],
		# Graslei East Quay (6)
		["crate", 15.8, -12.0, -14.0, 0.03], ["barrel", 16.2, -14.2, 42.0, 0.03],
		["keg", 15.2, -31.5, 0.0, 0.03], ["oil_barrel", 15.6, -29.8, 0.0, 0.03],
		["wool_bale", 17.4, 18.5, 24.0, 0.03], ["barrel", 18.2, 31.0, 18.0, 0.03],
		# Vrijdagmarkt Bazaar Square (6)
		["crate", 45.8, -13.0, 8.0, 0.03], ["wool_bale", 50.2, -14.5, 22.0, 0.03],
		["barrel", 46.2, -3.5, 36.0, 0.03], ["keg", 53.8, -1.8, 0.0, 0.03],
		["crate", 57.5, -10.5, -12.0, 0.03], ["oil_barrel", 58.2, -4.8, 0.0, 0.03],
		# Patershol Quarter (3)
		["barrel", -38.5, 21.0, 14.0, 0.03], ["keg", -49.5, 21.5, 0.0, 0.03],
		["crate", -37.2, 24.5, -18.0, 0.03],
		# Gravensteen Bailey & Drawbridge Approach (3)
		["crate", -49.2, -51.5, 16.0, 0.03], ["keg", -47.5, -56.5, 0.0, 0.03],
		["oil_barrel", -47.2, -48.5, 0.0, 0.03],
	]
	_prop_spawns.clear()
	for r in raw:
		var px := float(r[1])
		var pz := float(r[2])
		var gy := TerrainMath.sample_ground_y(px, pz)
		_prop_spawns.append({
			"kind": str(r[0]),
			"pos": Vector3(px, gy + float(r[4]), pz),
			"yaw": float(r[3]),
		})
	reset_physics_props()


func reset_physics_props() -> void:
	for rb in physics_props:
		if is_instance_valid(rb):
			rb.queue_free()
	physics_props.clear()

	var mat_wool := _make_flat_mat("WoolBaleCloth", Color(0.76, 0.72, 0.62), 0.96, 0.0)
	var mat_oil := _make_flat_mat("OilBarrelTar", Color(0.18, 0.14, 0.12), 0.64, 0.06)

	for spec in _prop_spawns:
		var kind: String = spec["kind"]
		var rb := RigidBody3D.new()
		rb.position = spec["pos"]
		rb.rotation_degrees = Vector3(0.0, spec["yaw"], 0.0)
		rb.linear_damp = 0.35
		rb.angular_damp = 0.65
		rb.set_meta("prop_kind", kind)
		rb.set_meta("flammable", true)
		rb.set_meta("explosive", kind == "keg")
		rb.set_meta("oil", kind == "oil_barrel")
		rb.set_meta("burning", false)

		var cs := CollisionShape3D.new()
		if kind == "crate":
			rb.mass = 12.0
			var box := BoxShape3D.new()
			box.size = Vector3(0.74, 0.74, 0.74)
			cs.shape = box
			cs.position = Vector3(0.0, 0.37, 0.0)
			rb.add_child(cs)
			rb.add_child(loader.instantiate_glb("physics_crate"))
		elif kind == "barrel" or kind == "oil_barrel":
			rb.mass = 16.0
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.31
			cyl.height = 0.88
			cs.shape = cyl
			cs.position = Vector3(0.0, 0.44, 0.0)
			rb.add_child(cs)
			var vis: Node3D = loader.instantiate_glb("physics_barrel")
			if kind == "oil_barrel":
				_tint_subtree_material(vis, mat_oil)
			rb.add_child(vis)
		elif kind == "keg":
			rb.mass = 10.0
			var cyl2 := CylinderShape3D.new()
			cyl2.radius = 0.27
			cyl2.height = 0.76
			cs.shape = cyl2
			cs.position = Vector3(0.0, 0.38, 0.0)
			rb.add_child(cs)
			rb.add_child(loader.instantiate_glb("powder_keg"))
		else:
			rb.mass = 9.0
			var hb := BoxShape3D.new()
			hb.size = Vector3(1.18, 0.72, 0.82)
			cs.shape = hb
			cs.position = Vector3(0.0, 0.36, 0.0)
			rb.add_child(cs)
			var hmi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.18, 0.72, 0.82)
			hmi.mesh = bm
			hmi.material_override = mat_wool
			hmi.position = Vector3(0.0, 0.36, 0.0)
			rb.add_child(hmi)

		world_root.add_child(rb)
		physics_props.append(rb)


# ---------------------------------------------------------------------------
# Geometry & Material Helpers
# ---------------------------------------------------------------------------

func _tint_subtree_material(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for ch in node.get_children():
		_tint_subtree_material(ch, mat)


func _offset_mesh_named(node: Node, substr: String, delta_pos: Vector3) -> void:
	if node is MeshInstance3D and str(node.name).to_lower().find(substr) != -1:
		(node as Node3D).position += delta_pos
	for ch in node.get_children():
		_offset_mesh_named(ch, substr, delta_pos)


func _make_pbr_triplanar(tex_name: String, tint: Color, uv_scale: float = 0.34, rough: float = 0.88, normal_scale: float = 0.85) -> StandardMaterial3D:
	var cache_key := "tri_%s_%s_%.2f_%.2f_%.2f" % [tex_name, tint.to_html(false), uv_scale, rough, normal_scale]
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key] as StandardMaterial3D
	var mat: StandardMaterial3D = null
	if tex_name == "roof_slate":
		mat = StandardMaterial3D.new()
		var alb := load("res://assets/models/village_poc/textures/slate_roof_albedo.png") as Texture2D
		var nrm := load("res://assets/models/village_poc/textures/slate_roof_normal.png") as Texture2D
		if alb != null:
			mat.albedo_texture = alb
		if nrm != null:
			mat.normal_enabled = true
			mat.normal_texture = nrm
			mat.normal_scale = normal_scale
	elif loader != null:
		mat = loader.make_pbr_material(tex_name, Vector3.ONE * uv_scale, maxf(rough, 0.84), normal_scale)
	else:
		mat = StandardMaterial3D.new()
	mat.resource_name = cache_key
	mat.albedo_color = tint
	mat.roughness = maxf(rough, 0.84)
	mat.metallic = 0.0
	mat.metallic_specular = 0.12
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[cache_key] = mat
	return mat


func _make_hd2d_pbr(cache_key: String, tex_base: String, tint: Color, uv_scale: float = 0.55, rough: float = 0.88, metal: float = 0.0, normal_scale: float = 0.90) -> StandardMaterial3D:
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.resource_name = cache_key
	mat.albedo_color = tint
	var alb_path := "res://assets/hd2d/textures/%s.png" % tex_base
	var nrm_path := "res://assets/hd2d/textures/%s_n.png" % tex_base
	if ResourceLoader.exists(alb_path):
		var alb := load(alb_path) as Texture2D
		if alb != null:
			mat.albedo_texture = alb
	if ResourceLoader.exists(nrm_path):
		var nrm := load(nrm_path) as Texture2D
		if nrm != null:
			mat.normal_enabled = true
			mat.normal_texture = nrm
			mat.normal_scale = normal_scale
	mat.roughness = rough
	mat.metallic = metal
	if metal <= 0.02:
		mat.metallic_specular = 0.14
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[cache_key] = mat
	return mat


func _make_flat_mat(key: String, col: Color, rough: float = 0.88, metal: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	_mat_cache[key] = m
	return m


func _add_col_box(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	body.add_child(cs)


func _add_static_box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material, cast_sh: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = box_name + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_static_cyl(parent: Node3D, cname: String, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, cast_sh: bool = true, rot_deg: Vector3 = Vector3.ZERO, segs: int = 10) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = cname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = cname + "_Mesh"
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(r_top, r_bot)
	sh.height = height
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_fence_run(parent: Node3D, p0: Vector2, p1: Vector2, posts: int, skip_start: bool, skip_end: bool) -> void:
	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var n_posts := maxi(2, posts)
	for i in range(n_posts):
		if (i == 0 and skip_start) or (i == n_posts - 1 and skip_end):
			continue
		var t := float(i) / float(n_posts - 1)
		var pt := p0.lerp(p1, t)
		_add_static_box(parent, "FencePost", Vector3(0.18, 1.24, 0.18),
			Vector3(pt.x, TerrainMath.sample_ground_y(pt.x, pt.y) + 0.56, pt.y), mat_dark, true)
	for i in range(n_posts - 1):
		var a := p0.lerp(p1, float(i) / float(n_posts - 1))
		var b := p0.lerp(p1, float(i + 1) / float(n_posts - 1))
		var mid := (a + b) * 0.5
		var seg_len := a.distance_to(b)
		var yaw := rad_to_deg(atan2(b.x - a.x, b.y - a.y))
		var my := TerrainMath.sample_ground_y(mid.x, mid.y)
		_add_static_box(parent, "FenceRailHi", Vector3(0.08, 0.12, seg_len - 0.14),
			Vector3(mid.x, my + 0.96, mid.y), mat_oak, false, Vector3(0.0, yaw, 0.0))
		_add_static_box(parent, "FenceRailLo", Vector3(0.08, 0.12, seg_len - 0.14),
			Vector3(mid.x, my + 0.52, mid.y), mat_oak, false, Vector3(0.0, yaw, 0.0))


func _add_chimney_smoke(parent: Node3D, local_pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.name = "ChimneySmoke"
	p.position = local_pos
	p.amount = 12
	p.lifetime = 3.8
	p.emitting = true
	p.direction = Vector3(0.32, 1.0, 0.16).normalized()
	p.spread = 16.0
	p.initial_velocity_min = 0.65
	p.initial_velocity_max = 1.15
	p.gravity = Vector3(0.16, 0.22, 0.08)
	p.damping_min = 0.25
	p.damping_max = 0.45
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.42))
	sc.add_point(Vector2(0.45, 1.10))
	sc.add_point(Vector2(1.0, 2.05))
	p.scale_amount_curve = sc
	var grad := Gradient.new()
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(0.76, 0.74, 0.70, 0.0))
	grad.add_point(0.18, Color(0.76, 0.74, 0.70, 0.28))
	grad.add_point(0.62, Color(0.72, 0.70, 0.68, 0.14))
	grad.set_offset(grad.get_point_count() - 1, 1.0)
	grad.set_color(grad.get_point_count() - 1, Color(0.70, 0.68, 0.66, 0.0))
	p.color_ramp = grad

	var qm := QuadMesh.new()
	qm.size = Vector2(0.88, 0.88)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.albedo_texture = _get_soft_smoke_tex()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	qm.material = mat
	p.mesh = qm
	parent.add_child(p)


func _get_soft_smoke_tex() -> ImageTexture:
	if _mat_cache.has("__soft_smoke_tex"):
		return _mat_cache["__soft_smoke_tex"] as ImageTexture
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for py in range(32):
		for px in range(32):
			var dx: float = (float(px) - 15.5) / 14.5
			var dy: float = (float(py) - 15.5) / 14.5
			var r2: float = dx * dx + dy * dy
			var a: float = clampf(exp(-r2 * 2.6) * (1.0 - smoothstep(0.65, 1.0, sqrt(r2))), 0.0, 1.0)
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var tex := ImageTexture.create_from_image(img)
	_mat_cache["__soft_smoke_tex"] = tex
	return tex
