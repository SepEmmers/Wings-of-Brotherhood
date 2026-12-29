class_name BrabantFensBuilder3D
extends RefCounted

## Builds the flagship 384m x 384m "Brabant Mill-Weir & Reed-Fens" 3D map
## (X, Z in [-192, +192]) using Forward+ Golden-Hour lighting, a 6-material
## terrain splat shader, rolling square-to-circle Flanders horizon, sinuous river
## & millrace water, bespoke fortress/bridge/quay/barge/shrine hero setpieces,
## a rideable 3D Flemish warhorse, interactive physics props, and chunked foliage.

const LAYOUT_JSON_PATH := "res://data/brabant_fens_layout.json"
const TerrainMath := preload("res://scripts/world3d/BrabantTerrainMath3D.gd")
const GoldenHourEnvScript := preload("res://scripts/3d/golden_hour_environment.gd")
const ProceduralMaterialsScript := preload("res://scripts/3d/procedural_materials.gd")
const ProceduralTreesScript := preload("res://scripts/village3d/Village3DProceduralTrees.gd")
const FoliageSystemScript := preload("res://scripts/village3d/Village3DFoliageSystem.gd")

# Duck-typed interface expected by WorldClock3D, InteriorManager3D, SandboxPhysics3D, and audits
var loader = null
var world_root: Node3D = null
var open_world_mode: bool = false
var golden_env = null
var proc_materials = null
var sun_light: DirectionalLight3D = null
var sky_mat: ProceduralSkyMaterial = null
var world_env: WorldEnvironment = null
var lantern_lights: Array[OmniLight3D] = []
var physics_props: Array[RigidBody3D] = []
var watermill_wheel_pivot: AnimatableBody3D = null
var windmill_sails_pivot: AnimatableBody3D = null
var settlement_layout = null
var foliage_system: Village3DFoliageSystem = null
var procedural_trees: Village3DProceduralTrees = null
var terrain_splat_mat: ShaderMaterial = null
var water_shader_mat: ShaderMaterial = null
var current_mood: String = "afternoon"

# Story & interactive landmark references for Wave 3B / 3C
var bastion_gate_node: Node3D = null
var weir_sluice_gate_node: Node3D = null
var blood_barge_node: Node3D = null
var smuggler_barge_node: Node3D = null
var horse_mount_node: Node3D = null

var _layout_root: Node3D = null
var _json_lanterns: Array[Node3D] = []
var _prop_spawns: Array[Dictionary] = []
var _mat_cache: Dictionary = {}
var _campfire_light: OmniLight3D = null
var _shrine_light: OmniLight3D = null
var _beacon_light: OmniLight3D = null
var _rowboats: Array[Node3D] = []
var _elapsed: float = 0.0
var _watermill_building: Node3D = null
var _windmill_building: Node3D = null
var _has_foliage_built: bool = false
var _chunk_state: Dictionary = {}
var _chunk_base_state: Dictionary = {}


static func get_required_glb_names() -> PackedStringArray:
	var seen: Dictionary = {}
	var out: PackedStringArray = PackedStringArray()
	for base_glb in ["lantern_post", "physics_crate", "physics_barrel", "powder_keg", "wooden_rowboat", "wooden_horse_cart"]:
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


func sample_ground_y(x: float, z: float) -> float:
	return TerrainMath.sample_ground_y(x, z)


func sample_surface_type(world_pos: Vector3) -> String:
	return TerrainMath.sample_surface_type(world_pos.x, world_pos.z)


func begin_chunked_base(parent: Node3D, asset_loader) -> void:
	world_root = parent
	loader = asset_loader
	settlement_layout = self
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()
	_rowboats.clear()
	_has_foliage_built = false
	_chunk_state.clear()
	_chunk_base_state.clear()

	proc_materials = ProceduralMaterialsScript.new(asset_loader)
	procedural_trees = ProceduralTreesScript.new()
	foliage_system = FoliageSystemScript.new()

	if not open_world_mode:
		_setup_lighting_and_sky()

	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var nx := 128
	var nz := 128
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
		"half": 198.0,
		"nx": nx,
		"nz": nz,
		"row": 0,
		"heights": heights,
		"verts": verts,
		"normals": normals,
		"tangents": tangents,
		"uvs": uvs,
		"colors": colors,
		"wheat_rects": TerrainMath.get_wheat_rects(),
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
				var wheat_rects: Array = _chunk_base_state["wheat_rects"]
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

						# Vertex color splat weights:
						# R = cobble plaza/bridge approach, G = dirt road / damp mud bank,
						# B = wheat/loam field, A = steep cliff rock
						var c_dist := TerrainMath.cobble_signed_dist(x, z)
						var r_dist := TerrainMath.road_signed_dist(x, z)
						var riv_d := TerrainMath.river_signed_dist(x, z)
						var mr_d := TerrainMath.millrace_signed_dist(x, z)

						var w_cobble := 1.0 - smoothstep(-0.6, 1.4, c_dist)
						var w_road := (1.0 - smoothstep(-0.5, 1.8, r_dist)) * (1.0 - w_cobble * 0.85)
						var w_mud := (1.0 - smoothstep(-1.0, 3.2, minf(riv_d, mr_d))) * 0.92
						var w_dirt := clampf(maxf(w_road, w_mud), 0.0, 1.0)

						var w_loam := 0.0
						for wr in wheat_rects:
							var dx := maxf(absf(x - wr.get_center().x) - wr.size.x * 0.5, 0.0)
							var dz := maxf(absf(z - wr.get_center().y) - wr.size.y * 0.5, 0.0)
							var d_box := sqrt(dx * dx + dz * dz)
							w_loam = maxf(w_loam, 1.0 - smoothstep(0.0, 1.6, d_box))
						w_loam *= (1.0 - w_cobble) * (1.0 - w_road)

						var w_rock := 1.0 - smoothstep(0.76, 0.88, nrm.y)
						verts[idx] = Vector3(x, y, z)
						normals[idx] = nrm
						uvs[idx] = Vector2(tx, tz)
						colors[idx] = Color(w_cobble, w_dirt, w_loam, w_rock)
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
				terrain_splat_mat = _make_brabant_terrain_shader()

				var terrain: Node3D = _chunk_base_state["terrain"]
				var mi := MeshInstance3D.new()
				mi.name = "BrabantTerrainVisual"
				mi.mesh = amesh
				mi.material_override = terrain_splat_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				terrain.add_child(mi)
				mi.create_trimesh_collision()

				# Release large temporary arrays immediately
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
				_build_river_and_millrace_water()
				if not open_world_mode:
					_build_perimeter_bounds()
				var setpieces_root := Node3D.new()
				setpieces_root.name = "HeroSetpieces"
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
				while sp_idx < 8:
					match sp_idx:
						0: _build_stone_arch_bridge(sp_root)
						1: _build_millrace_footbridge(sp_root)
						2: _build_weir_bastion_and_quay(sp_root)
						3: _build_smuggler_reed_quay(sp_root)
						4: _build_campfire_and_butcher_roost(sp_root)
						5: _build_ropewalk_mooring_post(sp_root)
						6: _build_ancient_golden_shrine(sp_root)
						7: _build_flemish_warhorse(sp_root)
					sp_idx += 1
					if not sync_flush and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				_chunk_base_state["sp_idx"] = sp_idx
				if sp_idx >= 8:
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
	_build_spatial_audio_emitters()
	set_time_mood("afternoon")


func build(parent: Node3D, asset_loader) -> void:
	var t0 := Time.get_ticks_msec()
	build_base(parent, asset_loader)
	var t_sp := Time.get_ticks_msec()

	hot_reload_layout(asset_loader)
	var t_lay := Time.get_ticks_msec()
	build_post_layout()

	var dt := Time.get_ticks_msec() - t0
	print("BRABANT_FENS_BUILD_MS=%d (base=%d lay=%d props=%d) prop_cnt=%d lanterns=%d" % [
		dt, t_sp - t0, t_lay - t_sp, Time.get_ticks_msec() - t_lay,
		physics_props.size(), lantern_lights.size()
	])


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
	watermill_wheel_pivot = null
	windmill_sails_pivot = null
	_watermill_building = null
	_windmill_building = null
	_rowboats.clear()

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
	var py: float = float(b["water_y"]) if b.has("water_y") else (sample_ground_y(px, pz) + float(b.get("y_offset", 0.0)))
	var yaw := float(b.get("yaw", 0.0))
	var sc := float(b.get("scale", 1.0))

	var node: Node3D = loader.instantiate_glb(glb)
	node.name = bid
	node.position = Vector3(px, py, pz)
	node.rotation_degrees = Vector3(0.0, yaw, 0.0)
	node.scale = Vector3.ONE * sc

	if not bool(b.get("no_collider", false)):
		var col_sz := Vector3.ZERO
		var cs_arr: Array = b.get("col_size", [])
		if cs_arr.size() == 3:
			col_sz = Vector3(float(cs_arr[0]), float(cs_arr[1]), float(cs_arr[2]))
		else:
			col_sz = Vector3(6.0, 5.0, 5.0)
		loader.ensure_static_collider(node, col_sz, Vector3(0.0, col_sz.y * 0.5, 0.0))

	_layout_root.add_child(node)
	if bool(b.get("smoke", false)):
		var sp_arr: Array = b.get("smoke_pos", [1.6, 7.2, -0.5])
		_add_chimney_smoke(node, Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2])))

	if glb == "canal_watermill":
		_watermill_building = node
		_make_hollow_walkin_collider(node, Vector3(9.0, 7.6, 6.4), 2.1, 2.65, -1.0)
		_attach_watermill_wheel(node)
	elif glb == "guildhall_bailiff":
		_make_hollow_walkin_collider(node, Vector3(9.8, 10.8, 7.2), 2.1, 2.65, 1.0)
	elif glb == "post_windmill":
		_windmill_building = node
		_attach_windmill_sails(node)
	elif glb == "wooden_rowboat":
		_rowboats.append(node)
	elif glb == "bruges_noticeboard":
		_offset_mesh_named(node, "decree", Vector3(0.0, 0.0, 0.028))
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
			bool(fc.get("skip_start", false)),
			bool(fc.get("skip_end", false)),
		)

	for lt in data.get("lanterns", []):
		var lx := float(lt[0])
		var lz := float(lt[1])
		var lyaw := float(lt[2])
		var post: Node3D = loader.instantiate_glb("lantern_post")
		post.name = "LanternPost"
		post.position = Vector3(lx, sample_ground_y(lx, lz), lz)
		post.rotation_degrees = Vector3(0.0, lyaw, 0.0)
		loader.ensure_static_collider(post, Vector3(0.45, 3.2, 0.45), Vector3(0.0, 1.6, 0.0))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.36)
		light.light_energy = 1.65
		light.omni_range = 11.5
		light.omni_attenuation = 1.35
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
		"half_extent": 182.0,
		"grid_cells": 12,
		"lut_resolution": 128,
		"grass_chunk_size": 24.0,
		"clump_cell_size": 4.8,
		"clumps_per_cell": 2,
		"instances_per_clump": 6,
		"waterline_y": TerrainMath.WATERLINE_Y,
		"exclude_cb": Callable(TerrainMath, "is_foliage_excluded"),
		"water_edge_cb": Callable(TerrainMath, "is_water_edge"),
		"water_surface_cb": Callable(TerrainMath, "is_open_water"),
		"woodland_cb": Callable(TerrainMath, "is_woodland"),
		"wheat_rects": TerrainMath.get_wheat_rects(),
		"seed": 661144,
		"reed_attempts": 7500,
		"reed_cap": 2000,
		"lily_cap": 280,
		"woodland_fern_attempts": 3600,
		"woodland_fern_cap": 1200,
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
		push_warning("BrabantFensBuilder3D: Missing %s" % LAYOUT_JSON_PATH)
		_chunk_state = {"stage": "done"}
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_JSON_PATH))
	if not (parsed is Dictionary):
		push_error("BrabantFensBuilder3D: Invalid JSON in %s" % LAYOUT_JSON_PATH)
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
		push_warning("BrabantFensBuilder3D: Missing %s" % LAYOUT_JSON_PATH)
		return 0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_JSON_PATH))
	if not (parsed is Dictionary):
		push_error("BrabantFensBuilder3D: Invalid JSON in %s" % LAYOUT_JSON_PATH)
		return 0
	var data: Dictionary = parsed
	var count := 0
	for b in data.get("buildings", []):
		if _spawn_layout_building(b as Dictionary):
			count += 1

	_spawn_layout_fences_and_lanterns(data)

	var t_f0 := Time.get_ticks_msec()
	var tree_stats: Dictionary = procedural_trees.spawn_valley_trees_and_bushes(_layout_root, data, self, false)
	var t_f1 := Time.get_ticks_msec()
	var tree_positions: Array = tree_stats.get("tree_positions", [])
	_build_foliage_groundcover(data, tree_positions)
	var t_f2 := Time.get_ticks_msec()
	print("BRABANT_FOLIAGE_MS trees=%d groundcover=%d" % [t_f1 - t_f0, t_f2 - t_f1])
	return count


func apply_macro_canopy_ao(tree_positions: Array, world_min := Vector2(-196.0, -196.0), world_size := Vector2(392.0, 392.0)) -> void:
	if terrain_splat_mat == null or tree_positions.is_empty():
		return
	const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")
	var ao_tex := TerrainSamplerScript.bake_canopy_ao_map(tree_positions, world_min, world_size, 128, 5.2)
	terrain_splat_mat.set_shader_parameter("tex_canopy_ao", ao_tex)
	terrain_splat_mat.set_shader_parameter("canopy_ao_bounds", Vector4(
		world_min.x, world_min.y, 1.0 / maxf(world_size.x, 0.001), 1.0 / maxf(world_size.y, 0.001)
	))
	terrain_splat_mat.set_shader_parameter("use_canopy_ao", true)


func step_environment(delta: float, player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float) -> void:
	_elapsed += delta
	if watermill_wheel_pivot != null and is_instance_valid(watermill_wheel_pivot):
		watermill_wheel_pivot.rotation.z = -_elapsed * 0.92
	if windmill_sails_pivot != null and is_instance_valid(windmill_sails_pivot):
		windmill_sails_pivot.rotation.z = _elapsed * 0.36
	if blood_barge_node != null and is_instance_valid(blood_barge_node):
		blood_barge_node.position.y = TerrainMath.WATERLINE_Y + 0.08 + sin(_elapsed * 1.15) * 0.028
		blood_barge_node.rotation.z = sin(_elapsed * 0.88) * 0.020
		blood_barge_node.rotation.x = cos(_elapsed * 0.72) * 0.012
	if smuggler_barge_node != null and is_instance_valid(smuggler_barge_node):
		smuggler_barge_node.position.y = TerrainMath.WATERLINE_Y + 0.08 + cos(_elapsed * 1.28 + 0.9) * 0.030
		smuggler_barge_node.rotation.z = cos(_elapsed * 0.95 + 0.4) * 0.024
	for i in range(_rowboats.size()):
		var rb: Node3D = _rowboats[i]
		if is_instance_valid(rb):
			rb.position.y = TerrainMath.WATERLINE_Y + 0.06 + sin(_elapsed * 1.38 + float(i) * 1.9) * 0.022
			rb.rotation.z = sin(_elapsed * 1.05 + float(i) * 1.4) * 0.028
	if _campfire_light != null and is_instance_valid(_campfire_light):
		_campfire_light.light_energy = 3.2 + sin(_elapsed * 11.4) * 0.55 + cos(_elapsed * 6.8) * 0.25
	if _shrine_light != null and is_instance_valid(_shrine_light):
		_shrine_light.light_energy = 2.1 + sin(_elapsed * 2.4) * 0.35
	if _beacon_light != null and is_instance_valid(_beacon_light):
		_beacon_light.light_energy = 3.4 + sin(_elapsed * 8.2) * 0.42
	if _has_foliage_built and foliage_system != null:
		foliage_system.update_actors(player_pos, dragon_pos, dragon_scale)


func update_physics_machinery(time_sec: float) -> void:
	if watermill_wheel_pivot != null and is_instance_valid(watermill_wheel_pivot):
		watermill_wheel_pivot.rotation.z = -time_sec * 0.92
	if windmill_sails_pivot != null and is_instance_valid(windmill_sails_pivot):
		windmill_sails_pivot.rotation.z = time_sec * 0.36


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
	var energy := 2.20
	if current_mood == "sunset":
		energy = 2.95
	elif current_mood == "night":
		energy = 4.60
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


func set_foliage_quality(preset: String) -> Dictionary:
	if foliage_system != null and foliage_system.has_method("set_foliage_quality"):
		return foliage_system.set_foliage_quality(preset)
	return {}


func get_foliage_quality() -> String:
	if foliage_system != null and foliage_system.has_method("get_foliage_quality"):
		return foliage_system.get_foliage_quality()
	return "high"


# ---------------------------------------------------------------------------
# Environment & Sky
# ---------------------------------------------------------------------------

func _setup_lighting_and_sky() -> void:
	golden_env = GoldenHourEnvScript.new()
	golden_env.build(world_root)
	world_env = golden_env.world_env
	sky_mat = golden_env.sky_mat
	sun_light = golden_env.sun_light


# ---------------------------------------------------------------------------
# 128x128 Continuous Terrain Mesh + 6-Material Forward+ Splat Shader
# ---------------------------------------------------------------------------

func _build_terrain_mesh() -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := 198.0
	var nx := 128
	var nz := 128
	var wheat_rects := TerrainMath.get_wheat_rects()

	var grid: Array = []
	for iz in range(nz + 1):
		var tz := float(iz) / float(nz)
		var z := lerpf(-half, half, tz)
		var row: Array = []
		for ix in range(nx + 1):
			var tx := float(ix) / float(nx)
			var x := lerpf(-half, half, tx)
			var y := TerrainMath.sample_ground_y(x, z)
			var nrm := TerrainMath.sample_ground_normal(x, z, 0.9)

			# Vertex color splat weights:
			# R = cobble plaza/bridge approach, G = dirt road / damp mud bank,
			# B = wheat/loam field, A = steep cliff rock
			var c_dist := TerrainMath.cobble_signed_dist(x, z)
			var r_dist := TerrainMath.road_signed_dist(x, z)
			var riv_d := TerrainMath.river_signed_dist(x, z)
			var mr_d := TerrainMath.millrace_signed_dist(x, z)

			var w_cobble := 1.0 - smoothstep(-0.6, 1.4, c_dist)
			var w_road := (1.0 - smoothstep(-0.5, 1.8, r_dist)) * (1.0 - w_cobble * 0.85)
			var w_mud := (1.0 - smoothstep(-1.0, 3.2, minf(riv_d, mr_d))) * 0.92
			var w_dirt := clampf(maxf(w_road, w_mud), 0.0, 1.0)

			var w_loam := 0.0
			for wr in wheat_rects:
				var dx := maxf(absf(x - wr.get_center().x) - wr.size.x * 0.5, 0.0)
				var dz := maxf(absf(z - wr.get_center().y) - wr.size.y * 0.5, 0.0)
				var d_box := sqrt(dx * dx + dz * dz)
				w_loam = maxf(w_loam, 1.0 - smoothstep(0.0, 1.6, d_box))
			w_loam *= (1.0 - w_cobble) * (1.0 - w_road)

			var w_rock := 1.0 - smoothstep(0.76, 0.88, nrm.y)
			row.append([Vector3(x, y, z), Vector2(tx, tz), nrm, Color(w_cobble, w_dirt, w_loam, w_rock)])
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
	terrain_splat_mat = _make_brabant_terrain_shader()

	var mi := MeshInstance3D.new()
	mi.name = "BrabantTerrainVisual"
	mi.mesh = st.commit()
	mi.material_override = terrain_splat_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(mi)
	mi.create_trimesh_collision()


func _make_brabant_terrain_shader() -> ShaderMaterial:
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
uniform vec4 canopy_ao_bounds = vec4(-196.0, -196.0, 0.002551, 0.002551);
uniform float canopy_ao_strength = 0.82;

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
	float n_macro = fbm(wp * 0.055);
	float n_edge = (fbm(wp * 0.24) - 0.5) * 0.42;

	float w_cobble = clamp(v_splat.r + n_edge * 0.35 * v_splat.r, 0.0, 1.0);
	float w_dirt = clamp(v_splat.g + n_edge * 0.45 * v_splat.g, 0.0, 1.0);
	float w_loam = clamp(v_splat.b, 0.0, 1.0);
	float slope_rock = 1.0 - smoothstep(0.72, 0.85, v_wn.y);
	float w_rock = clamp(max(v_splat.a, slope_rock), 0.0, 1.0);

	// 1. Flanders sandstone cobbles
	vec2 uv_c = wp * 0.22;
	vec3 c_alb = texture(tex_cobble_alb, uv_c).rgb;
	vec3 c_nrm = texture(tex_cobble_nrm, uv_c).rgb;
	float c_luma = dot(c_alb, vec3(0.299, 0.587, 0.114));
	float c_var = h21(floor(wp * 1.9));
	c_alb = mix(vec3(c_luma), c_alb, 0.45) * mix(vec3(1.18, 1.08, 0.96), vec3(1.48, 1.32, 1.12), fbm(wp * 0.34));
	c_alb *= mix(vec3(0.88, 0.90, 0.95), vec3(1.10, 0.97, 0.88), c_var);

	// 2. Cart-rutted dirt & damp moss bank
	vec2 uv_d = wp * 0.24;
	vec3 d_alb = texture(tex_dirt_alb, uv_d).rgb;
	vec3 d_nrm = texture(tex_dirt_nrm, uv_d).rgb;
	float damp_bank = 1.0 - smoothstep(-0.52, 0.68, v_wp.y);
	vec3 moss_alb = vec3(0.18, 0.25, 0.13) * (0.85 + n_macro * 0.30);
	vec3 dirt_moss_alb = mix(d_alb, moss_alb, damp_bank * 0.58);

	// 3. Lush Flanders meadow grass
	vec2 uv_g = wp * 0.18;
	vec3 g_alb = texture(tex_grass_alb, uv_g).rgb * (0.90 + n_macro * 0.20);
	vec3 g_nrm = texture(tex_grass_nrm, uv_g).rgb;

	// 4. Rich tilled loam & golden wheat understory
	float furrow = 0.5 + 0.5 * sin(wp.x * 2.3 + wp.y * 0.35);
	vec3 loam_alb = mix(vec3(0.46, 0.36, 0.17), vec3(0.68, 0.56, 0.24), furrow * 0.72 + n_macro * 0.28);

	// 5. Triplanar mossy limestone cliff rock
	vec3 tw = pow(abs(v_wn), vec3(5.0));
	tw /= max(tw.x + tw.y + tw.z, 0.0001);
	vec3 r_alb = texture(tex_rock_alb, vec2(v_wp.z, v_wp.y) * 0.26).rgb * tw.x
		+ texture(tex_rock_alb, wp * 0.26).rgb * tw.y
		+ texture(tex_rock_alb, vec2(v_wp.x, v_wp.y) * 0.26).rgb * tw.z;
	vec3 r_nrm = texture(tex_rock_nrm, vec2(v_wp.z, v_wp.y) * 0.26).rgb * tw.x
		+ texture(tex_rock_nrm, wp * 0.26).rgb * tw.y
		+ texture(tex_rock_nrm, vec2(v_wp.x, v_wp.y) * 0.26).rgb * tw.z;
	r_alb *= mix(vec3(0.68, 0.72, 0.62), vec3(0.84, 0.80, 0.72), smoothstep(-0.2, 4.0, v_wp.y));

	vec3 alb = g_alb;
	vec3 nrm = g_nrm;
	float rough = 0.93;
	float spec = 0.10;

	alb = mix(alb, loam_alb, w_loam * 0.88);
	rough = mix(rough, 0.95, w_loam);

	alb = mix(alb, dirt_moss_alb, w_dirt * 0.92);
	nrm = mix(nrm, d_nrm, w_dirt);
	rough = mix(rough, mix(0.94, 0.86, damp_bank), w_dirt);

	alb = mix(alb, c_alb, w_cobble);
	nrm = mix(nrm, c_nrm, w_cobble);
	rough = mix(rough, 0.86, w_cobble);
	spec = mix(spec, 0.18, w_cobble);

	alb = mix(alb, r_alb, w_rock);
	nrm = mix(nrm, r_nrm, w_rock);
	rough = mix(rough, 0.92, w_rock);
	spec = mix(spec, 0.11, w_rock);

	if (use_canopy_ao) {
		vec2 ao_uv = clamp((wp - canopy_ao_bounds.xy) * canopy_ao_bounds.zw, vec2(0.001), vec2(0.999));
		float ao = texture(tex_canopy_ao, ao_uv).r;
		alb *= mix(1.0, ao, canopy_ao_strength * (1.0 - w_cobble * 0.65));
	}

	ALBEDO = alb;
	NORMAL_MAP = normalize(nrm);
	NORMAL_MAP_DEPTH = mix(0.85, 1.15, max(w_cobble, w_rock));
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
# Rolling Horizon Ring (Square-to-Circle Skirt — Zero Overlap / Zero Z-Fight!)
# ---------------------------------------------------------------------------

func _build_horizon_ring() -> void:
	var horizon := Node3D.new()
	horizon.name = "FlandersHorizon"
	world_root.add_child(horizon)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 18
	var segs := 96
	var inner_half := 196.5
	var r_outer := 540.0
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
			var patch := 0.5 + 0.5 * sin(x * 0.022 + z * 0.018)
			var col := Color(0.54, 0.66, 0.42).lerp(Color(0.74, 0.72, 0.48), patch)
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

	# Distant Flemish spire silhouette anchoring the far northern horizon
	var spire: Node3D = loader.instantiate_glb("distant_church_spire")
	spire.name = "HorizonDistantSpire"
	var sx := -118.0
	var sz := -312.0
	spire.position = Vector3(sx, TerrainMath.sample_horizon_hill_y(sx, sz) - 1.5, sz)
	spire.rotation_degrees = Vector3(0.0, 28.0, 0.0)
	spire.scale = Vector3.ONE * 1.45
	_mark_zfight_ignore_subtree(spire)
	horizon.add_child(spire)

	procedural_trees.spawn_horizon_forest(horizon, self, 205.0, 440.0, {
		"seed": 558822,
		"grove_count": 36,
		"inner_radius": 205.0,
		"outer_radius": 440.0,
		"hard_inner": 202.0,
		"hard_outer": 465.0,
		"sample_ground_cb": Callable(TerrainMath, "sample_horizon_hill_y"),
		"exclude_cb": func(tx: float, tz: float) -> bool: return TerrainMath.river_signed_dist(tx, tz) < 12.0,
	})


# ---------------------------------------------------------------------------
# Sinuous River & Millrace Water Plane (Stylized Forward+ Water Shader)
# ---------------------------------------------------------------------------

func _build_river_and_millrace_water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -128.0
	var x1 := 124.0
	var z0 := -196.0
	var z1 := 196.0
	var nx := 72
	var nz := 112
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
			# Emit water quads strictly near the river & millrace channels
			if TerrainMath.river_signed_dist(xc, zc) > 9.5 and TerrainMath.millrace_signed_dist(xc, zc) > 6.5:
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
uniform vec3 shallow_col : source_color = vec3(0.065, 0.145, 0.118);
uniform vec3 mid_col : source_color = vec3(0.028, 0.088, 0.092);
uniform vec3 deep_col : source_color = vec3(0.012, 0.048, 0.062);
uniform vec3 sky_warm_col : source_color = vec3(0.42, 0.34, 0.24);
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
	// Brabant River & Millrace flow south-southwest with rotated multi-octave ripples
	vec2 fdir = normalize(vec2(-0.36, 0.93));
	vec2 fperp = vec2(-fdir.y, fdir.x);
	vec2 fp = vec2(dot(p, fperp), dot(p, fdir));
	vec2 fp1 = vec2(fp.x * 0.96 + fp.y * 0.28, -fp.x * 0.28 + fp.y * 0.96);
	vec2 fp2 = vec2(fp.x * 0.96 - fp.y * 0.28, fp.x * 0.28 + fp.y * 0.96);
	float w1 = snoise(fp1 * vec2(1.45, 0.56) - vec2(0.0, t * 1.15));
	float w2 = snoise(fp2 * vec2(2.60, 0.96) + vec2(t * 0.12, -t * 1.65) + 14.3);
	float w3 = snoise(fp * vec2(4.40, 1.45) - vec2(t * 0.08, t * 2.25) + 33.7);
	return w1 * 0.50 + w2 * 0.32 + w3 * 0.18;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * 0.98;
	vec2 p = v_wp.xz;

	// Reverse-Z depth softness at shores & piers
	float raw_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	vp.xyz /= max(vp.w, 0.0001);
	vec4 w_behind = INV_VIEW_MATRIX * vec4(vp.xyz, 1.0);
	float water_depth = clamp(v_wp.y - w_behind.y, 0.0, 4.0);

	float eps = 0.16;
	float h0 = wave_h(p, t);
	float nx = (h0 - wave_h(p + vec2(eps, 0.0), t)) * 0.42;
	float nz = (h0 - wave_h(p + vec2(0.0, eps), t)) * 0.38;

	// Organic flowing downstream current glints & foam ribbons
	vec2 fdir = normalize(vec2(-0.36, 0.93));
	vec2 fperp = vec2(-fdir.y, fdir.x);
	vec2 fp = vec2(dot(p, fperp), dot(p, fdir));
	float s1 = snoise(fp * vec2(1.15, 0.34) - vec2(0.0, t * 1.38));
	float s2 = snoise(fp * vec2(2.40, 0.62) - vec2(0.0, t * 1.98) + 21.3);
	float current_ribbon = smoothstep(0.66, 0.90, s1 * 0.58 + s2 * 0.42) * smoothstep(0.10, 0.55, water_depth);

	// Interactive swimmer / barge ripple rings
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
			if (swimmer_splash_t > 0.01) {
				float srad = 0.28 + (1.0 - swimmer_splash_t) * 2.8;
				float band = exp(-pow((r_sw - srad) / 0.24, 2.0)) * swimmer_splash_t;
				wake_foam = max(wake_foam, band * 0.85);
			}
		}
	}

	float depth_t = clamp(water_depth / 1.6, 0.0, 1.0);
	vec3 col = mix(shallow_col, mid_col, smoothstep(0.10, 0.42, depth_t));
	col = mix(col, deep_col, smoothstep(0.45, 0.88, depth_t));
	col += vec3(0.032, 0.052, 0.048) * current_ribbon;

	vec3 vn = normalize(NORMAL + TANGENT * nx + BINORMAL * nz);
	float fresnel = pow(1.0 - clamp(dot(vn, normalize(VIEW)), 0.0, 1.0), 4.0);
	col = mix(col, sky_warm_col, clamp(fresnel * 0.28, 0.0, 0.24));

	// Gentle shoreline foam + dramatic white Weir-Sluice churn + flowing river ribbons
	float shore_foam = (1.0 - smoothstep(0.02, 0.22, water_depth)) * smoothstep(0.54, 0.82, h0);
	vec2 lp = (inverse(MODEL_MATRIX) * vec4(v_wp, 1.0)).xz;
	float weir_d = length(lp - vec2(23.5, -84.0));
	float weir_foam = (1.0 - smoothstep(3.0, 13.5, weir_d)) * smoothstep(0.32, 0.72, snoise(p * 1.45 - vec2(0.0, TIME * 2.2))) * 0.84;
	float mill_d = length(lp - vec2(-45.5, 14.0));
	float mill_foam = (1.0 - smoothstep(1.2, 5.5, mill_d)) * smoothstep(0.38, 0.72, snoise(p * 1.9 - vec2(0.0, TIME * 2.4))) * 0.74;

	float total_foam = clamp(max(max(shore_foam * 0.65, wake_foam), max(max(weir_foam, mill_foam), current_ribbon * 0.18)), 0.0, 0.90);
	col = mix(col, foam_col, total_foam);

	ALBEDO = col;
	NORMAL = vn;
	ROUGHNESS = 0.26;
	SPECULAR = 0.24;
	METALLIC = 0.0;
	ALPHA = clamp(mix(0.86, 0.98, smoothstep(0.0, 0.28, water_depth)), 0.0, 1.0);
}
"""
	water_shader_mat = ShaderMaterial.new()
	water_shader_mat.shader = sh
	var wmi := MeshInstance3D.new()
	wmi.name = "RiverAndMillraceWater"
	wmi.mesh = st.commit()
	wmi.material_override = water_shader_mat
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(wmi)


# ---------------------------------------------------------------------------
# Perimeter World Bounds (+-186m)
# ---------------------------------------------------------------------------

func _build_perimeter_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	world_root.add_child(bounds)
	var b := 186.0
	var walls := [
		[Vector3(b * 2.0 + 4.0, 18.0, 2.0), Vector3(0.0, 8.0, -b)],
		[Vector3(b * 2.0 + 4.0, 18.0, 2.0), Vector3(0.0, 8.0, b)],
		[Vector3(2.0, 18.0, b * 2.0 + 4.0), Vector3(-b, 8.0, 0.0)],
		[Vector3(2.0, 18.0, b * 2.0 + 4.0), Vector3(b, 8.0, 0.0)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[0]
		cs.shape = bs
		cs.position = w[1]
		bounds.add_child(cs)


# ---------------------------------------------------------------------------
# Hero Setpieces (Strict >= 0.04m Offsets & 100% StaticBody3D Coverage)
# ---------------------------------------------------------------------------

func _build_stone_arch_bridge(parent: Node3D) -> void:
	var bx := TerrainMath.river_center_x(6.0)
	var bz := 6.0
	var root := Node3D.new()
	root.name = "Hero_StoneArchBridge"
	root.position = Vector3(bx, 0.0, bz)
	parent.add_child(root)

	var mat_stone: Material = loader.get_canal_stone_material()
	var mat_cobble: Material = proc_materials.get_material("cobble")

	# Scaled grand Flanders stone arch bridge spanning the river channel cleanly
	var bridge_sx := 2.15
	var bridge_sy := 1.38
	var bridge_sz := 1.48
	var bridge_base_y := 0.56
	var half_span := 3.70 * bridge_sx # 7.955m

	var bridge_glb: Node3D = loader.instantiate_glb("stone_canal_bridge")
	bridge_glb.name = "StoneBridgeArchMesh"
	bridge_glb.scale = Vector3(bridge_sx, bridge_sy, bridge_sz)
	bridge_glb.position = Vector3(0.0, bridge_base_y, 0.0)
	# Disable flat/coarse GLB colliders so our precision curved arch deck + parapet colliders own collision 100%
	for old_sb in bridge_glb.find_children("*", "StaticBody3D", true, false):
		for ch_cs in old_sb.get_children():
			if ch_cs is CollisionShape3D:
				(ch_cs as CollisionShape3D).disabled = true
	root.add_child(bridge_glb)

	# Precision 10-segment curved arch deck collider matching stone_canal_bridge's exact parabola:
	# deck_top_y(t) = bridge_base_y + (1.04 * (1 - t^2) + 0.03) * bridge_sy
	var deck_sb := StaticBody3D.new()
	deck_sb.name = "BridgeDeckWalkCol"
	root.add_child(deck_sb)
	var arch_segs := 10
	var deck_w := 5.20
	var slab_thick := 0.36
	for i in range(arch_segs):
		var t0 := (float(i) / float(arch_segs)) * 2.0 - 1.0
		var t1 := (float(i + 1) / float(arch_segs)) * 2.0 - 1.0
		var x0 := t0 * half_span
		var x1 := t1 * half_span
		var y0 := bridge_base_y + (1.04 * (1.0 - t0 * t0) + 0.03) * bridge_sy
		var y1 := bridge_base_y + (1.04 * (1.0 - t1 * t1) + 0.03) * bridge_sy
		var seg_dx := x1 - x0
		var seg_dy := y1 - y0
		var seg_len := sqrt(seg_dx * seg_dx + seg_dy * seg_dy) + 0.14
		var slope_rad := atan2(seg_dy, seg_dx)
		var xm := 0.5 * (x0 + x1)
		var ym := 0.5 * (y0 + y1)

		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(seg_len, slab_thick, deck_w)
		cs.shape = box
		# Offset normal downward by slab_thick*0.5 so TOP surface sits flush on the cobblestones
		var nrm := Vector3(-sin(slope_rad), cos(slope_rad), 0.0)
		cs.position = Vector3(xm, ym, 0.0) - nrm * (slab_thick * 0.5)
		cs.rotation.z = slope_rad
		deck_sb.add_child(cs)

		# Curved parapet wall colliders along both edges of the bridge arch
		for sz in [-2.88, 2.88]:
			var pcs := CollisionShape3D.new()
			var pbox := BoxShape3D.new()
			pbox.size = Vector3(seg_len, 1.10, 0.52)
			pcs.shape = pbox
			pcs.position = Vector3(xm, ym + 0.52, sz)
			pcs.rotation.z = slope_rad
			deck_sb.add_child(pcs)

	# Smooth sloped cobblestone approach ramps joining the road cleanly to both bridge ends!
	var end_y := bridge_base_y + 0.03 * bridge_sy
	for side in [-1.0, 1.0]:
		var x_inner := float(side) * (half_span - 0.10)
		var x_outer := float(side) * (half_span + 4.80)
		var y_outer := sample_ground_y(bx + x_outer, bz) - 0.04
		var y_inner := end_y
		var rdx := x_inner - x_outer
		var rdy := y_inner - y_outer
		var rlen := sqrt(rdx * rdx + rdy * rdy) + 0.35
		var rslope := atan2(rdy, rdx)
		if side < 0.0:
			rslope = atan2(y_inner - y_outer, absf(rdx))
		else:
			rslope = atan2(y_outer - y_inner, absf(rdx))
		var rxm := 0.5 * (x_inner + x_outer)
		var rym := 0.5 * (y_inner + y_outer)
		var r_nrm := Vector3(-sin(rslope), cos(rslope), 0.0)

		# Solid foundation abutment under the ramp extending deep into riverbank
		_add_static_box(root, "BridgeAbutment_%s" % ("W" if side < 0.0 else "E"),
			Vector3(absf(rdx) + 0.4, 2.8, 6.22), Vector3(rxm, minf(y_outer, y_inner) - 1.46, 0.0), mat_stone, true)

		# Visual + walkable sloped cobblestone ramp (top surface flush from road to bridge!)
		var ramp_sb := StaticBody3D.new()
		ramp_sb.name = "BridgeApproachRamp_%s" % ("W" if side < 0.0 else "E")
		ramp_sb.position = Vector3(rxm, rym, 0.0) - r_nrm * 0.14
		ramp_sb.rotation.z = rslope
		var r_mi := MeshInstance3D.new()
		var r_bm := BoxMesh.new()
		r_bm.size = Vector3(rlen, 0.28, 5.4)
		r_mi.mesh = r_bm
		r_mi.material_override = mat_cobble
		ramp_sb.add_child(r_mi)
		var r_cs := CollisionShape3D.new()
		var r_sh := BoxShape3D.new()
		r_sh.size = Vector3(rlen, 0.28, 5.4)
		r_cs.shape = r_sh
		ramp_sb.add_child(r_cs)
		root.add_child(ramp_sb)

		# Matching sloped stone approach parapets framing the ramp
		for sz in [-2.82, 2.82]:
			var p_sb := StaticBody3D.new()
			p_sb.name = "ApproachParapet"
			p_sb.position = Vector3(rxm, rym + 0.48, sz)
			p_sb.rotation.z = rslope
			var p_mi := MeshInstance3D.new()
			var p_bm := BoxMesh.new()
			p_bm.size = Vector3(rlen - 0.2, 1.02, 0.50)
			p_mi.mesh = p_bm
			p_mi.material_override = mat_stone
			p_sb.add_child(p_mi)
			var p_cs := CollisionShape3D.new()
			var p_sh := BoxShape3D.new()
			p_sh.size = Vector3(rlen - 0.2, 1.02, 0.56)
			p_cs.shape = p_sh
			p_sb.add_child(p_cs)
			root.add_child(p_sb)


func _build_millrace_footbridge(parent: Node3D) -> void:
	var bx := -45.5
	var bz := 10.0
	var bank_w_y := sample_ground_y(bx - 5.6, bz)
	var bank_e_y := sample_ground_y(bx + 5.6, bz)
	var deck_y := maxf(0.86, maxf(bank_w_y, bank_e_y) + 0.14)

	var root := Node3D.new()
	root.name = "Hero_MillraceFootbridge"
	root.position = Vector3(bx, deck_y, bz)
	parent.add_child(root)

	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_stone: Material = proc_materials.get_material("limestone")

	_add_static_box(root, "FootbridgeDeck", Vector3(8.2, 0.28, 4.4), Vector3(0.0, 0.08, 0.0), mat_oak, true)
	# Grounded stone bank abutments + timber pilings extending deep into the riverbed (zero floating!)
	for side in [-1.0, 1.0]:
		_add_static_box(root, "SillAbutment", Vector3(1.15, 2.40, 4.9), Vector3(float(side) * 4.0, -1.16, 0.0), mat_stone, true)
		for pz in [-1.85, 1.85]:
			_add_static_cyl(root, "BridgePiling", 0.20, 0.22, 2.4, Vector3(float(side) * 2.2, -1.15, pz), mat_dark, true)
		# Smooth sloped oak approach ramps connecting deck top (+0.22 local) seamlessly down to both riverbanks!
		var bank_y_local := (bank_w_y if side < 0.0 else bank_e_y) - deck_y - 0.04
		var x_in := float(side) * 4.05
		var x_out := float(side) * 6.55
		var y_in := 0.22
		var y_out := minf(0.18, bank_y_local)
		var rdx := absf(x_out - x_in)
		var rdy := y_in - y_out
		var rlen := sqrt(rdx * rdx + rdy * rdy) + 0.24
		var rslope := atan2(rdy, rdx) if side < 0.0 else -atan2(rdy, rdx)
		var rxm := 0.5 * (x_in + x_out)
		var rym := 0.5 * (y_in + y_out)
		var rnrm := Vector3(-sin(rslope), cos(rslope), 0.0)
		var ramp_sb := StaticBody3D.new()
		ramp_sb.name = "MillbridgeRamp_%s" % ("W" if side < 0.0 else "E")
		ramp_sb.position = Vector3(rxm, rym, 0.0) - rnrm * 0.12
		ramp_sb.rotation.z = rslope
		var r_mi := MeshInstance3D.new()
		var r_bm := BoxMesh.new()
		r_bm.size = Vector3(rlen, 0.24, 4.26)
		r_mi.mesh = r_bm
		r_mi.material_override = mat_oak
		ramp_sb.add_child(r_mi)
		var r_cs := CollisionShape3D.new()
		var r_sh := BoxShape3D.new()
		r_sh.size = Vector3(rlen, 0.24, 4.4)
		r_cs.shape = r_sh
		ramp_sb.add_child(r_cs)
		root.add_child(ramp_sb)
	for sz in [-2.05, 2.05]:
		_add_static_box(root, "HandrailTop", Vector3(8.0, 0.14, 0.16), Vector3(0.0, 1.04, sz), mat_dark, true)
		_add_static_box(root, "HandrailMid", Vector3(7.8, 0.10, 0.12), Vector3(0.0, 0.62, sz), mat_oak, false)
		for px in [-3.6, -1.2, 1.2, 3.6]:
			_add_static_box(root, "RailPost", Vector3(0.18, 0.96, 0.18), Vector3(px, 0.56, sz), mat_dark, true)


func _build_weir_bastion_and_quay(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Hero_InquisitorWeirBastion"
	parent.add_child(root)

	var mat_stone: Material = loader.get_canal_stone_material()
	var mat_trim: Material = proc_materials.get_material("limestone_trim")
	var mat_slate: Material = proc_materials.get_material("slate")
	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_iron := _make_flat_mat("BastionIron", Color(0.17, 0.18, 0.20), 0.46, 0.68)
	var mat_crimson := _make_flat_mat("InquisitorCrimson", Color(0.48, 0.11, 0.10), 0.90, 0.0)
	var mat_cobble: Material = proc_materials.get_material("cobble")

	var py := 4.60
	var qy := 0.90

	# 1. Bastion courtyard stone retaining walls & parapet merlons
	var wall_defs := [
		["WestWall_N", Vector3(1.8, 5.2, 12.6), Vector3(47.2, py - 1.0, -94.0)],
		["WestWall_S", Vector3(1.8, 5.2, 12.6), Vector3(47.2, py - 1.0, -74.0)],
		["NorthWall", Vector3(32.0, 4.4, 1.8), Vector3(64.0, py + 1.0, -100.8)],
		["SouthWall", Vector3(32.0, 4.4, 1.8), Vector3(64.0, py + 1.0, -67.2)],
		["EastWall", Vector3(1.8, 4.4, 31.8), Vector3(80.6, py + 1.0, -84.0)],
	]
	for wd in wall_defs:
		_add_static_box(root, wd[0], wd[1], wd[2], mat_stone, true)
	# Parapet crenellations (strictly elevated above wall top so zero coplanar faces!)
	for mx in range(52, 79, 4):
		_add_static_box(root, "MerlonN", Vector3(1.6, 0.95, 1.95), Vector3(float(mx), py + 3.68, -100.8), mat_trim, true)
		_add_static_box(root, "MerlonS", Vector3(1.6, 0.95, 1.95), Vector3(float(mx), py + 3.68, -67.2), mat_trim, true)
	for mz in range(-98, -69, 4):
		_add_static_box(root, "MerlonE", Vector3(1.95, 0.95, 1.6), Vector3(80.6, py + 3.68, float(mz)), mat_trim, true)

	# Courtyard cobble terrace cap (+0.08m above terrain plateau)
	_add_static_box(root, "BastionYardPad", Vector3(29.8, 0.22, 30.2), Vector3(64.0, py + 0.04, -84.0), mat_cobble, false)

	# Gatehouse piers & lintel framing the Iron Portcullis Gate at (47.2, 4.60, -84.0)
	_add_static_box(root, "GatePierN", Vector3(2.8, 7.6, 2.2), Vector3(47.2, py + 2.8, -87.4), mat_trim, true)
	_add_static_box(root, "GatePierS", Vector3(2.8, 7.6, 2.2), Vector3(47.2, py + 2.8, -80.6), mat_trim, true)
	_add_static_box(root, "GateLintel", Vector3(3.1, 2.1, 9.2), Vector3(47.2, py + 6.4, -84.0), mat_stone, true)
	_add_static_box(root, "GateBanner", Vector3(0.14, 3.2, 1.6), Vector3(45.55, py + 6.1, -84.0), mat_crimson, true)

	# Animated / unlockable Iron Portcullis Gate (`bastion_gate_node`)
	bastion_gate_node = Node3D.new()
	bastion_gate_node.name = "BastionPortcullisGate"
	bastion_gate_node.position = Vector3(47.2, py, -84.0)
	root.add_child(bastion_gate_node)
	for bz_i in range(-2, 3):
		_add_static_cyl(bastion_gate_node, "PortcullisBar_%d" % bz_i, 0.08, 0.08, 4.9,
			Vector3(0.0, 2.55, float(bz_i) * 0.92), mat_iron, true)
	for hy in [0.95, 2.45, 3.95]:
		_add_static_box(bastion_gate_node, "PortcullisCross", Vector3(0.18, 0.14, 4.5), Vector3(0.0, hy, 0.0), mat_iron, true)

	# 2. Corner Watchtower rising dramatically above NE bastion corner
	var tx := 76.0
	var tz := -97.0
	_add_static_box(root, "WatchtowerShaft", Vector3(6.6, 12.6, 6.6), Vector3(tx, py + 6.1, tz), mat_stone, true)
	_add_static_box(root, "WatchtowerGallery", Vector3(7.6, 1.4, 7.6), Vector3(tx, py + 12.8, tz), mat_dark, true)
	var roof_sb := StaticBody3D.new()
	roof_sb.name = "WatchtowerRoof"
	roof_sb.position = Vector3(tx, py + 15.8, tz)
	var roof_mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.25
	cone.bottom_radius = 4.9
	cone.height = 4.6
	cone.radial_segments = 8
	roof_mi.mesh = cone
	roof_mi.material_override = mat_slate
	roof_sb.add_child(roof_mi)
	var rcs := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(6.4, 4.2, 6.4)
	rcs.shape = rbox
	roof_sb.add_child(rcs)
	root.add_child(roof_sb)
	# Warm beacon brazier on tower gallery corner
	var brazier_pos := Vector3(tx - 3.3, py + 13.7, tz + 3.3)
	_add_static_cyl(root, "BeaconBrazier", 0.45, 0.30, 0.55, brazier_pos, mat_iron, true)
	_beacon_light = OmniLight3D.new()
	_beacon_light.name = "BastionBeaconLight"
	_beacon_light.light_color = Color(1.0, 0.62, 0.24)
	_beacon_light.light_energy = 3.4
	_beacon_light.omni_range = 24.0
	_beacon_light.omni_attenuation = 1.25
	_beacon_light.position = brazier_pos + Vector3(0.0, 0.85, 0.0)
	root.add_child(_beacon_light)

	# 3. Wide Stone Stairway connecting Blood-Barge Quay (+0.90m) up to Bastion Gate (+4.60m)
	# Non-overlapping step runs + stone cheek walls eliminate all coplanar side/bottom faces!
	var steps := 10
	var run_x := (46.6 - 39.2) / float(steps)
	for i in range(steps):
		var frac := float(i) / float(steps - 1)
		var sx := 39.2 + (float(i) + 0.5) * run_x
		var sy := lerpf(qy + 0.24, py - 0.06, frac)
		var step_h := 0.55
		_add_static_box(root, "BastionStep_%d" % i, Vector3(run_x - 0.004, step_h, 4.10),
			Vector3(sx, sy - step_h * 0.5, -84.0), mat_trim, true)
	# Continuous recessed stone backing wedge beneath the steps
	_add_static_box(root, "BastionStairRampUnder", Vector3(8.2, 1.8, 3.8),
		Vector3(43.2, 1.45, -84.0), mat_stone, true, Vector3(0.0, 0.0, 26.0))
	# Flanking limestone stair cheek parapets
	for sz_c in [-2.32, 2.32]:
		_add_static_box(root, "BastionStairCheek", Vector3(8.4, 2.8, 0.52),
			Vector3(43.0, 1.95, -84.0 + sz_c), mat_stone, true, Vector3(0.0, 0.0, 26.0))

	# 4. Mechanical Weir Sluice Gate & Rope-Winch Wheel at (+36, -76)
	weir_sluice_gate_node = Node3D.new()
	weir_sluice_gate_node.name = "WeirSluiceGateAndWinch"
	weir_sluice_gate_node.position = Vector3(36.0, TerrainMath.WATERLINE_Y, -76.0)
	root.add_child(weir_sluice_gate_node)
	for side_z in [-2.1, 2.1]:
		_add_static_box(weir_sluice_gate_node, "SluicePost", Vector3(0.55, 5.4, 0.55), Vector3(0.0, 2.5, side_z), mat_dark, true)
	_add_static_box(weir_sluice_gate_node, "SluiceBeamTop", Vector3(0.70, 0.58, 5.1), Vector3(0.0, 5.05, 0.0), mat_dark, true)
	_add_static_box(weir_sluice_gate_node, "SluiceLeaf", Vector3(0.32, 2.8, 3.6), Vector3(0.0, 1.55, 0.0), mat_oak, true)
	for str_y in [0.7, 1.55, 2.4]:
		_add_static_box(weir_sluice_gate_node, "SluiceIronStrap", Vector3(0.40, 0.14, 3.68), Vector3(0.0, str_y, 0.0), mat_iron, false)
	# Winch wheel beside the sluice frame
	_add_static_cyl(weir_sluice_gate_node, "WinchAxle", 0.14, 0.14, 1.4, Vector3(0.65, 2.2, 2.45), mat_iron, true, Vector3(0.0, 0.0, 90.0))
	var wheel_sb := StaticBody3D.new()
	wheel_sb.name = "WinchWheel"
	wheel_sb.position = Vector3(1.15, 2.2, 2.45)
	var torus_mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.78
	tm.rings = 18
	tm.ring_segments = 8
	torus_mi.mesh = tm
	torus_mi.material_override = mat_dark
	torus_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	wheel_sb.add_child(torus_mi)
	var wcs := CollisionShape3D.new()
	var wcy := CylinderShape3D.new()
	wcy.radius = 0.78
	wcy.height = 0.25
	wcs.shape = wcy
	wcs.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	wheel_sb.add_child(wcs)
	weir_sluice_gate_node.add_child(wheel_sb)

	# 5. Barred Stage-1 Drainage Culvert at (+42, -96)
	var culv := Node3D.new()
	culv.name = "DrainageCulvert"
	culv.position = Vector3(42.0, qy, -96.0)
	root.add_child(culv)
	_add_static_box(culv, "CulvertFrameN", Vector3(1.6, 2.8, 0.7), Vector3(0.0, 1.1, -1.5), mat_trim, true)
	_add_static_box(culv, "CulvertFrameS", Vector3(1.6, 2.8, 0.7), Vector3(0.0, 1.1, 1.5), mat_trim, true)
	_add_static_box(culv, "CulvertLintel", Vector3(1.75, 0.85, 3.8), Vector3(0.0, 2.55, 0.0), mat_stone, true)
	_add_static_box(culv, "CulvertRecess", Vector3(0.45, 2.2, 2.4), Vector3(0.55, 1.0, 0.0), _make_flat_mat("CulvertVoid", Color(0.04, 0.04, 0.05), 0.96, 0.0), true)
	for gr_z in [-0.85, -0.42, 0.0, 0.42, 0.85]:
		_add_static_cyl(culv, "CulvertBar", 0.05, 0.05, 2.2, Vector3(-0.35, 1.05, gr_z), mat_iron, true)

	# 6. Timber Blood-Barge Quay (+38, -84 -> river edge at x = 29.0)
	var quay := Node3D.new()
	quay.name = "BloodBargeQuay"
	quay.position = Vector3(33.5, qy, -84.0)
	root.add_child(quay)
	_add_static_box(quay, "QuayDeck", Vector3(9.6, 0.34, 10.6), Vector3(0.0, -0.02, 0.0), mat_oak, true)
	for qx in [-4.2, -1.4, 1.4, 4.2]:
		for qz in [-4.6, 0.0, 4.6]:
			_add_static_cyl(quay, "QuayPiling", 0.24, 0.28, 3.6, Vector3(qx, -1.85, qz), mat_dark, false)
	for bz_m in [-3.8, 3.8]:
		_add_static_cyl(quay, "QuayBollard", 0.16, 0.18, 0.82, Vector3(-4.2, 0.54, bz_m), mat_dark, true)

	# 7. Moored Inquisitor Blood-Barge (`blood_barge_node` at (+23.5, -84))
	blood_barge_node = _build_river_barge(
		root, "InquisitorBloodBarge", Vector3(23.5, TerrainMath.WATERLINE_Y + 0.08, -84.0),
		0.0, 3.8, 12.2, Color(0.20, 0.13, 0.09), true
	)
	# Gangplank bridging Quay deck to Blood-Barge
	_add_static_box(root, "BloodBargeGangplank", Vector3(4.6, 0.14, 1.35),
		Vector3(27.2, 0.68, -84.0), mat_oak, true, Vector3(0.0, 0.0, 11.0))


func _build_smuggler_reed_quay(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Hero_SmugglerReedQuay"
	parent.add_child(root)

	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_brass := _make_flat_mat("RiverBellBrass", Color(0.76, 0.56, 0.20), 0.34, 0.82)

	# Timber pier extending east from (-56, +88) to estuary edge at (-36.5, +88)
	_add_static_box(root, "SmugglerPierDeck", Vector3(20.0, 0.30, 4.4), Vector3(-46.2, 0.52, 88.0), mat_oak, true)
	for px in [-55.0, -50.0, -45.0, -40.0, -36.8]:
		for pz in [86.2, 89.8]:
			_add_static_cyl(root, "PierPiling", 0.20, 0.24, 3.2, Vector3(px, -1.05, pz), mat_dark, false)

	# Brass River-Barge Bell Post at (-44, +88)
	var bell_post := Node3D.new()
	bell_post.name = "BrassRiverBellPost"
	bell_post.position = Vector3(-44.0, 0.68, 86.2)
	root.add_child(bell_post)
	_add_static_box(bell_post, "BellTimberPost", Vector3(0.24, 3.1, 0.24), Vector3(0.0, 1.55, 0.0), mat_dark, true)
	_add_static_box(bell_post, "BellArm", Vector3(0.18, 0.18, 1.15), Vector3(0.0, 2.95, 0.52), mat_oak, true)
	_add_static_cyl(bell_post, "BrassRiverBell", 0.14, 0.30, 0.44, Vector3(0.0, 2.55, 0.92), mat_brass, true)

	# Moored Smuggler's River Barge (`smuggler_barge_node` at (-34, +88))
	smuggler_barge_node = _build_river_barge(
		root, "SmugglerRiverBarge", Vector3(-34.0, TerrainMath.WATERLINE_Y + 0.08, 88.0),
		12.0, 3.4, 10.6, Color(0.32, 0.22, 0.13), false
	)


func _build_river_barge(parent: Node3D, bname: String, pos: Vector3, yaw_deg: float, width: float, length: float, hull_col: Color, is_inquisitor: bool) -> Node3D:
	var barge := Node3D.new()
	barge.name = bname
	barge.position = pos
	barge.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(barge)

	var mat_hull := _make_flat_mat(bname + "_Hull", hull_col, 0.88, 0.0)
	var mat_deck: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_canvas := _make_flat_mat("BargeCanvas", Color(0.62, 0.56, 0.46) if not is_inquisitor else Color(0.46, 0.11, 0.10), 0.94, 0.0)

	# Solid hull & recessed cargo deck (strict >= 0.04m offsets so zero coplanar faces!)
	_add_static_box(barge, "HullBase", Vector3(width, 0.68, length), Vector3(0.0, 0.22, 0.0), mat_hull, true)
	_add_static_box(barge, "DeckFloor", Vector3(width - 0.62, 0.12, length - 0.90), Vector3(0.0, 0.64, 0.0), mat_deck, true)
	for sx in [-1.0, 1.0]:
		_add_static_box(barge, "Gunwale", Vector3(0.28, 0.50, length - 0.68), Vector3(float(sx) * (width * 0.5 - 0.14), 0.85, 0.0), mat_dark, true)
	for sz in [-1.0, 1.0]:
		_add_static_box(barge, "EndBulkhead", Vector3(width + 0.12, 0.52, 0.34), Vector3(0.0, 0.86, float(sz) * (length * 0.5 - 0.17)), mat_dark, true)

	# Cabin / tarp canopy
	if is_inquisitor:
		_add_static_box(barge, "SternCabin", Vector3(width - 0.9, 1.9, 3.4), Vector3(0.0, 1.62, -length * 0.26), mat_hull, true)
		_add_static_box(barge, "CabinRoof", Vector3(width - 0.5, 0.22, 3.9), Vector3(0.0, 2.66, -length * 0.26), mat_dark, true)
		_add_static_cyl(barge, "BannerMast", 0.10, 0.12, 4.8, Vector3(0.0, 3.0, length * 0.22), mat_dark, true)
		_add_static_box(barge, "BannerCloth", Vector3(0.10, 2.4, 1.4), Vector3(0.14, 4.1, length * 0.22 + 0.72), mat_canvas, true)
	else:
		_add_static_box(barge, "CargoCanopy", Vector3(width - 0.7, 1.55, 4.2), Vector3(0.0, 1.44, -1.2), mat_canvas, true)
		_add_static_cyl(barge, "CargoBarrel", 0.30, 0.30, 0.86, Vector3(-0.7, 1.12, 2.4), mat_dark, true)
		_add_static_cyl(barge, "CargoBarrel2", 0.30, 0.30, 0.86, Vector3(0.45, 1.12, 2.7), mat_dark, true)

	# Warm glowing bow lantern
	var lpos := Vector3(0.0, 1.95, length * 0.44)
	_add_static_cyl(barge, "BowLanternPost", 0.08, 0.10, 1.15, Vector3(0.0, 1.38, length * 0.44), mat_dark, true)
	var b_light := OmniLight3D.new()
	b_light.light_color = Color(1.0, 0.72, 0.34)
	b_light.light_energy = 2.0
	b_light.omni_range = 10.0
	b_light.position = lpos
	barge.add_child(b_light)
	lantern_lights.append(b_light)
	return barge


func _make_brabant_pbr_mat(key: String, alb_path: String, nrm_path: String, tint: Color, uv_scale: float = 0.65, rough: float = 0.90, metal: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = tint
	if ResourceLoader.exists(alb_path):
		m.albedo_texture = load(alb_path) as Texture2D
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if not nrm_path.is_empty() and ResourceLoader.exists(nrm_path):
		m.normal_enabled = true
		m.normal_texture = load(nrm_path) as Texture2D
		m.normal_scale = 0.90
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	m.roughness = rough
	m.metallic = metal
	_mat_cache[key] = m
	return m


func _build_campfire_and_butcher_roost(parent: Node3D) -> void:
	var gx := 18.0
	var gz := 30.0
	var gy := sample_ground_y(gx, gz)
	var root := Node3D.new()
	root.name = "Hero_CampfireButcherRoost"
	root.position = Vector3(gx, gy, gz)
	parent.add_child(root)

	var mat_stone: Material = proc_materials.get_material("limestone")
	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_endgrain := _make_brabant_pbr_mat(
		"ButcherEndGrain",
		"res://assets/models/village_poc/textures/oak_timber_albedo.png",
		"res://assets/models/village_poc/textures/oak_timber_normal.png",
		Color(0.58, 0.44, 0.28),
		1.25,
		0.88,
		0.0
	)
	var mat_iron := _make_brabant_pbr_mat(
		"CampWroughtIron",
		"res://assets/hd2d/textures/tex_wrought_iron.png",
		"res://assets/hd2d/textures/tex_wrought_iron_n.png",
		Color(0.24, 0.23, 0.25),
		1.4,
		0.50,
		0.68
	)
	var mat_ash := _make_brabant_pbr_mat(
		"CampCharredAsh",
		"res://assets/hd2d/textures/tex_charred_soil.png",
		"res://assets/hd2d/textures/tex_charred_soil_n.png",
		Color(0.32, 0.28, 0.25),
		0.95,
		0.96,
		0.0
	)
	var mat_ember_bed := _make_flat_mat("CharcoalEmberBed", Color(0.18, 0.09, 0.05), 0.94, 0.0)
	mat_ember_bed.emission_enabled = true
	mat_ember_bed.emission = Color(0.88, 0.30, 0.06)
	mat_ember_bed.emission_energy_multiplier = 0.85
	var mat_steel := _make_flat_mat("CleaverForgedSteel", Color(0.28, 0.29, 0.32), 0.46, 0.72)

	# Dark charcoal ash bed (proud of ground by 0.04m, zero Z-fight) + glowing coal core
	_add_static_cyl(root, "CampAshBed", 0.94, 1.14, 0.08, Vector3(0.0, 0.04, 0.0), mat_ash, false)
	_add_static_cyl(root, "CampEmberBed", 0.36, 0.62, 0.14, Vector3(0.0, 0.11, 0.0), mat_ember_bed, false)

	# Irregular hearth cobbles ring seated firmly into the ash bed
	var cobble_count := 11
	for i in range(cobble_count):
		var ang := (float(i) / float(cobble_count)) * TAU
		var cw := 0.38 + (float(i % 3) * 0.05)
		var ch := 0.22 + (float((i + 1) % 3) * 0.045)
		var cd := 0.30 + (float(i % 2) * 0.05)
		var rr := 0.95 + (0.04 if (i % 2 == 0) else -0.03)
		var tilt := 4.0 if (i % 2 == 0) else -5.0
		_add_static_box(
			root, "FireStone_%d" % i, Vector3(cw, ch, cd),
			Vector3(cos(ang) * rr, ch * 0.44, sin(ang) * rr), mat_stone, true,
			Vector3(tilt, -rad_to_deg(ang) + float((i % 3) - 1) * 7.0, 0.0)
		)

	# Crossed oak firewood logs over the glowing ember mound
	_add_static_cyl(root, "FireLogA", 0.095, 0.115, 1.24, Vector3(0.0, 0.17, 0.0), mat_dark, true, Vector3(90.0, 22.0, 0.0))
	_add_static_cyl(root, "FireLogB", 0.095, 0.110, 1.18, Vector3(0.0, 0.25, 0.0), mat_dark, true, Vector3(90.0, 112.0, 0.0))
	_add_static_cyl(root, "FireLogC", 0.075, 0.092, 0.88, Vector3(0.18, 0.27, -0.14), mat_dark, true, Vector3(58.0, -38.0, 0.0))
	_add_static_cyl(root, "FireLogD", 0.075, 0.088, 0.84, Vector3(-0.16, 0.26, 0.16), mat_dark, true, Vector3(62.0, 145.0, 0.0))

	# Layered glowing flame core & rising ember particles
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.50, 0.12)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.54, 0.14)
	fmat.emission_energy_multiplier = 3.2
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var fmat_inner := StandardMaterial3D.new()
	fmat_inner.albedo_color = Color(1.0, 0.82, 0.34)
	fmat_inner.emission_enabled = true
	fmat_inner.emission = Color(1.0, 0.78, 0.28)
	fmat_inner.emission_energy_multiplier = 3.8
	fmat_inner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var flame := MeshInstance3D.new()
	flame.name = "CampfireFlame"
	var fc := CylinderMesh.new()
	fc.top_radius = 0.05
	fc.bottom_radius = 0.32
	fc.height = 0.68
	flame.mesh = fc
	flame.material_override = fmat
	flame.position = Vector3(0.0, 0.48, 0.0)
	root.add_child(flame)

	var flame_inner := MeshInstance3D.new()
	flame_inner.name = "CampfireFlameCore"
	var fic := CylinderMesh.new()
	fic.top_radius = 0.03
	fic.bottom_radius = 0.18
	fic.height = 0.46
	flame_inner.mesh = fic
	flame_inner.material_override = fmat_inner
	flame_inner.position = Vector3(0.04, 0.40, -0.02)
	flame_inner.rotation_degrees = Vector3(4.0, 28.0, -5.0)
	root.add_child(flame_inner)

	var embers := CPUParticles3D.new()
	embers.name = "CampfireEmbers"
	embers.amount = 24
	embers.lifetime = 1.4
	embers.position = Vector3(0.0, 0.56, 0.0)
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 28.0
	embers.initial_velocity_min = 0.8
	embers.initial_velocity_max = 1.8
	embers.gravity = Vector3(0.12, 0.65, -0.08)
	var em := BoxMesh.new()
	em.size = Vector3(0.05, 0.05, 0.05)
	em.material = fmat_inner
	embers.mesh = em
	root.add_child(embers)

	_campfire_light = OmniLight3D.new()
	_campfire_light.light_color = Color(1.0, 0.62, 0.24)
	_campfire_light.light_energy = 3.2
	_campfire_light.omni_range = 14.0
	_campfire_light.position = Vector3(0.0, 1.20, 0.0)
	root.add_child(_campfire_light)

	# Three-legged iron-banded oak butcher block + angled forged cleaver + rustic bench
	_add_static_cyl(root, "ButcherSlab", 0.45, 0.46, 0.34, Vector3(2.2, 0.73, 0.6), mat_oak, true)
	_add_static_cyl(root, "ButcherTopBoard", 0.41, 0.41, 0.05, Vector3(2.2, 0.905, 0.6), mat_endgrain, true)
	_add_static_cyl(root, "ButcherHoopHi", 0.468, 0.468, 0.06, Vector3(2.2, 0.80, 0.6), mat_iron, true)
	_add_static_cyl(root, "ButcherHoopLo", 0.474, 0.474, 0.06, Vector3(2.2, 0.63, 0.6), mat_iron, true)
	for li in range(3):
		var la := deg_to_rad(float(li) * 120.0 + 25.0)
		_add_static_box(
			root, "ButcherLeg_%d" % li, Vector3(0.13, 0.60, 0.13),
			Vector3(2.2 + cos(la) * 0.29, 0.29, 0.6 + sin(la) * 0.29), mat_dark, true,
			Vector3(-sin(la) * 10.0, -rad_to_deg(la), cos(la) * 10.0)
		)
	# Forged darkened-steel cleaver tilted naturally into the chopping block (no white glare card!)
	_add_static_box(root, "ButcherCleaverBlade", Vector3(0.024, 0.14, 0.28), Vector3(2.26, 0.955, 0.58), mat_steel, false, Vector3(0.0, 32.0, -56.0))
	_add_static_box(root, "ButcherCleaverSpine", Vector3(0.032, 0.026, 0.28), Vector3(2.30, 1.005, 0.58), mat_iron, false, Vector3(0.0, 32.0, -56.0))
	_add_static_cyl(root, "ButcherCleaverHandle", 0.028, 0.032, 0.18, Vector3(2.12, 1.00, 0.45), mat_dark, false, Vector3(84.0, 32.0, -24.0))

	_add_static_box(root, "CampBench", Vector3(2.2, 0.14, 0.48), Vector3(-2.1, 0.46, -0.8), mat_oak, true, Vector3(0.0, 32.0, 0.0))
	for bl in [-0.75, 0.75]:
		_add_static_box(root, "BenchLeg", Vector3(0.18, 0.44, 0.42), Vector3(-2.1 + cos(deg_to_rad(32.0)) * bl, 0.22, -0.8 - sin(deg_to_rad(32.0)) * bl), mat_dark, true, Vector3(0.0, 32.0, 0.0))


func _build_ropewalk_mooring_post(parent: Node3D) -> void:
	var rx := 12.0
	var rz := 22.0
	var ry := sample_ground_y(rx, rz)
	var root := Node3D.new()
	root.name = "Hero_RopewalkMooringPost"
	root.position = Vector3(rx, ry, rz)
	parent.add_child(root)

	var mat_stone: Material = proc_materials.get_material("limestone")
	var mat_trim: Material = proc_materials.get_material("limestone_trim")
	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_iron := _make_brabant_pbr_mat(
		"MooringWroughtIron",
		"res://assets/hd2d/textures/tex_wrought_iron.png",
		"res://assets/hd2d/textures/tex_wrought_iron_n.png",
		Color(0.22, 0.22, 0.24),
		1.4,
		0.48,
		0.70
	)
	var mat_rope := _make_brabant_pbr_mat(
		"HempRopeWoven",
		"res://assets/hd2d/textures/tex_burlap_weave.png",
		"res://assets/hd2d/textures/tex_burlap_weave_n.png",
		Color(0.68, 0.56, 0.36),
		2.2,
		0.95,
		0.0
	)

	# Stone cobble base pad + raised plinth collar
	_add_static_box(root, "MooringStonePad", Vector3(1.56, 0.20, 1.56), Vector3(0.0, 0.08, 0.0), mat_stone, true)
	_add_static_cyl(root, "MooringCollar", 0.34, 0.40, 0.14, Vector3(0.0, 0.23, 0.0), mat_trim, true)

	# Weathered banded oak mooring bollard with iron cross-pin & forged mooring ring
	_add_static_cyl(root, "OakBollard", 0.19, 0.23, 1.08, Vector3(0.0, 0.80, 0.0), mat_dark, true)
	_add_static_cyl(root, "BollardCap", 0.17, 0.22, 0.10, Vector3(0.0, 1.38, 0.0), mat_oak, true)
	_add_static_cyl(root, "BollardBandHi", 0.212, 0.215, 0.06, Vector3(0.0, 1.22, 0.0), mat_iron, true)
	_add_static_cyl(root, "BollardBandLo", 0.232, 0.236, 0.06, Vector3(0.0, 0.46, 0.0), mat_iron, true)
	_add_static_cyl(root, "BollardCrossPin", 0.044, 0.044, 0.72, Vector3(0.0, 1.10, 0.0), mat_iron, true, Vector3(0.0, 28.0, 90.0))

	# Iron eye-bracket & hanging mooring ring on bollard front
	_add_static_box(root, "MooringRingMount", Vector3(0.10, 0.12, 0.10), Vector3(0.0, 0.82, 0.22), mat_iron, true)
	var ring_body := StaticBody3D.new()
	ring_body.name = "MooringIronRing"
	ring_body.position = Vector3(0.0, 0.74, 0.27)
	ring_body.rotation_degrees = Vector3(72.0, 0.0, 0.0)
	var ring_mi := MeshInstance3D.new()
	var rt := TorusMesh.new()
	rt.inner_radius = 0.075
	rt.outer_radius = 0.115
	rt.rings = 14
	rt.ring_segments = 8
	ring_mi.mesh = rt
	ring_mi.material_override = mat_iron
	ring_body.add_child(ring_mi)
	var ring_cs := CollisionShape3D.new()
	var ring_sh := CylinderShape3D.new()
	ring_sh.radius = 0.115
	ring_sh.height = 0.04
	ring_cs.shape = ring_sh
	ring_body.add_child(ring_cs)
	root.add_child(ring_body)

	# Stacked coiled hemp rope wrapped cleanly around the base + spare flat deck coil
	var base_coils := [
		[0.24, 0.34, 0.33],
		[0.23, 0.31, 0.40],
		[0.22, 0.29, 0.47],
	]
	for ci in range(base_coils.size()):
		var cfg: Array = base_coils[ci]
		var cb := StaticBody3D.new()
		cb.name = "RopeCoilBase_%d" % ci
		cb.position = Vector3(0.0, float(cfg[2]), 0.0)
		var cmi := MeshInstance3D.new()
		var ct := TorusMesh.new()
		ct.inner_radius = float(cfg[0])
		ct.outer_radius = float(cfg[1])
		ct.rings = 18
		ct.ring_segments = 8
		cmi.mesh = ct
		cmi.material_override = mat_rope
		cb.add_child(cmi)
		var ccs := CollisionShape3D.new()
		var csh := CylinderShape3D.new()
		csh.radius = float(cfg[1])
		csh.height = float(cfg[1]) - float(cfg[0])
		ccs.shape = csh
		cb.add_child(ccs)
		root.add_child(cb)

	var deck_coils := [
		[0.14, 0.22, 0.22],
		[0.19, 0.27, 0.22],
	]
	for di in range(deck_coils.size()):
		var dcfg: Array = deck_coils[di]
		var db := StaticBody3D.new()
		db.name = "RopeCoilDeck_%d" % di
		db.position = Vector3(0.46, float(dcfg[2]), 0.34)
		var dmi := MeshInstance3D.new()
		var dt := TorusMesh.new()
		dt.inner_radius = float(dcfg[0])
		dt.outer_radius = float(dcfg[1])
		dt.rings = 16
		dt.ring_segments = 8
		dmi.mesh = dt
		dmi.material_override = mat_rope
		db.add_child(dmi)
		var dcs := CollisionShape3D.new()
		var dsh := CylinderShape3D.new()
		dsh.radius = float(dcfg[1])
		dsh.height = float(dcfg[1]) - float(dcfg[0])
		dcs.shape = dsh
		db.add_child(dcs)
		root.add_child(db)


func _build_ancient_golden_shrine(parent: Node3D) -> void:
	var sx := 92.0
	var sz := 74.0
	var sy := sample_ground_y(sx, sz)
	var root := Node3D.new()
	root.name = "Hero_AncientGoldenShrine"
	root.position = Vector3(sx, sy, sz)
	root.rotation_degrees = Vector3(0.0, -135.0, 0.0)
	parent.add_child(root)

	var mat_stone: Material = proc_materials.get_material("limestone")
	# Canon Golden Dragon look: obsidian-black stone/metal with luminous royal-gold filigree!
	var mat_obsidian := _make_flat_mat("ShrineObsidian", Color(0.11, 0.11, 0.13), 0.34, 0.22)
	var mat_gold := _make_flat_mat("ShrineRoyalGold", Color(0.92, 0.70, 0.20), 0.26, 0.90)
	mat_gold.emission_enabled = true
	mat_gold.emission = Color(0.96, 0.68, 0.18)
	mat_gold.emission_energy_multiplier = 1.85

	# Stepped mossy dais
	_add_static_box(root, "ShrineStepA", Vector3(5.6, 0.30, 4.8), Vector3(0.0, 0.12, 0.0), mat_stone, true)
	_add_static_box(root, "ShrineStepB", Vector3(4.2, 0.26, 3.6), Vector3(0.0, 0.40, 0.0), mat_stone, true)
	# Twin standing monoliths + carved lintel arch
	_add_static_box(root, "MonolithL", Vector3(0.95, 4.4, 0.85), Vector3(-1.45, 2.55, -0.45), mat_stone, true)
	_add_static_box(root, "MonolithR", Vector3(0.95, 4.4, 0.85), Vector3(1.45, 2.55, -0.45), mat_stone, true)
	_add_static_box(root, "MonolithLintel", Vector3(4.4, 0.88, 1.05), Vector3(0.0, 5.15, -0.45), mat_stone, true)
	# Obsidian & royal-gold rune pedestal
	_add_static_box(root, "RunePedestal", Vector3(1.25, 1.38, 1.05), Vector3(0.0, 1.22, 0.22), mat_obsidian, true)
	_add_static_box(root, "RuneTablet", Vector3(0.86, 1.08, 0.16), Vector3(0.0, 2.15, 0.22), mat_obsidian, true)
	_add_static_box(root, "RuneFiligreeBand", Vector3(0.92, 0.10, 0.22), Vector3(0.0, 2.25, 0.22), mat_gold, false)
	_add_static_box(root, "RuneFiligreeSpine", Vector3(0.10, 0.86, 0.28), Vector3(0.0, 2.15, 0.22), mat_gold, false)

	_shrine_light = OmniLight3D.new()
	_shrine_light.light_color = Color(1.0, 0.78, 0.30)
	_shrine_light.light_energy = 2.1
	_shrine_light.omni_range = 12.0
	_shrine_light.position = Vector3(0.0, 2.6, 0.9)
	root.add_child(_shrine_light)


# ---------------------------------------------------------------------------
# Rideable 3D Flemish Warhorse (`horse_mount_node` at (+32, +24))
# ---------------------------------------------------------------------------

class FlemishWarhorse3D extends CharacterBody3D:
	var _vel: Vector3 = Vector3.ZERO
	var _mounted: bool = false
	var _saddle_pivot: Node3D = null
	var _body_pivot: Node3D = null
	var _head_pivot: Node3D = null
	var _leg_pivots: Array[Node3D] = []
	var _stride_phase: float = 0.0
	var _idle_t: float = 0.0
	var _ground_cb: Callable = Callable()

	func setup_horse(ground_cb: Callable) -> void:
		name = "FlemishWarhorseMount"
		_ground_cb = ground_cb

		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.56
		cap.height = 1.85
		cs.shape = cap
		cs.position = Vector3(0.0, 1.05, 0.0)
		add_child(cs)

		var coat := _m(Color(0.36, 0.19, 0.10), 0.78)
		var mane := _m(Color(0.12, 0.08, 0.06), 0.88)
		var blaze := _m(Color(0.88, 0.84, 0.76), 0.85)
		var saddle := _m(Color(0.24, 0.14, 0.08), 0.68)
		var brass := _m(Color(0.82, 0.62, 0.22), 0.32, 0.82)

		_body_pivot = Node3D.new()
		_body_pivot.name = "HorseBody"
		add_child(_body_pivot)

		# Muscular Flemish barrel chest & haunches
		_box(_body_pivot, "Barrel", Vector3(0.76, 0.74, 1.66), Vector3(0.0, 1.24, 0.0), coat)
		_box(_body_pivot, "Withers", Vector3(0.68, 0.26, 0.66), Vector3(0.0, 1.60, 0.42), coat)
		_box(_body_pivot, "Tail", Vector3(0.16, 0.78, 0.18), Vector3(0.0, 1.12, -0.92), mane, Vector3(-16.0, 0.0, 0.0))

		# Neck, sculpted head, blaze, ears & dark mane
		_head_pivot = Node3D.new()
		_head_pivot.position = Vector3(0.0, 1.48, 0.68)
		_body_pivot.add_child(_head_pivot)
		_box(_head_pivot, "Neck", Vector3(0.38, 0.78, 0.44), Vector3(0.0, 0.30, 0.22), coat, Vector3(32.0, 0.0, 0.0))
		_box(_head_pivot, "Mane", Vector3(0.14, 0.76, 0.18), Vector3(0.0, 0.36, 0.02), mane, Vector3(32.0, 0.0, 0.0))
		_box(_head_pivot, "Head", Vector3(0.30, 0.32, 0.62), Vector3(0.0, 0.66, 0.58), coat, Vector3(24.0, 0.0, 0.0))
		_box(_head_pivot, "Blaze", Vector3(0.10, 0.26, 0.12), Vector3(0.0, 0.68, 0.84), blaze, Vector3(24.0, 0.0, 0.0))
		for ex in [-0.10, 0.10]:
			_box(_head_pivot, "Ear", Vector3(0.07, 0.18, 0.07), Vector3(ex, 0.86, 0.38), coat, Vector3(12.0, 0.0, 0.0))
		_box(_head_pivot, "BridleRing", Vector3(0.34, 0.06, 0.08), Vector3(0.0, 0.56, 0.72), brass, Vector3(24.0, 0.0, 0.0))

		# Leather saddle & brass stirrups
		_box(_body_pivot, "SaddleSeat", Vector3(0.82, 0.18, 0.72), Vector3(0.0, 1.66, -0.02), saddle)
		_box(_body_pivot, "SaddlePommel", Vector3(0.54, 0.20, 0.18), Vector3(0.0, 1.76, 0.28), saddle)
		_box(_body_pivot, "SaddleCantle", Vector3(0.56, 0.20, 0.18), Vector3(0.0, 1.76, -0.32), saddle)
		for sx in [-0.44, 0.44]:
			_box(_body_pivot, "StirrupStrap", Vector3(0.06, 0.48, 0.08), Vector3(sx, 1.38, 0.02), saddle)
			_box(_body_pivot, "StirrupIron", Vector3(0.08, 0.10, 0.14), Vector3(sx, 1.12, 0.02), brass)

		_saddle_pivot = Node3D.new()
		_saddle_pivot.name = "SaddlePivot"
		# Player origin is at feet (y=0), so seating at y=1.12 rests hips cleanly IN the saddle with boots by stirrups
		_saddle_pivot.position = Vector3(0.0, 1.12, -0.02)
		_body_pivot.add_child(_saddle_pivot)

		# 4 articulated legs
		for lp in [
			Vector3(-0.26, 0.94, 0.58), Vector3(0.26, 0.94, 0.58),
			Vector3(-0.26, 0.94, -0.58), Vector3(0.26, 0.94, -0.58),
		]:
			var pivot := Node3D.new()
			pivot.position = lp
			_body_pivot.add_child(pivot)
			_box(pivot, "UpperLeg", Vector3(0.20, 0.52, 0.22), Vector3(0.0, -0.24, 0.0), coat)
			_box(pivot, "LowerLeg", Vector3(0.14, 0.44, 0.14), Vector3(0.0, -0.66, 0.0), coat)
			_box(pivot, "Hoof", Vector3(0.20, 0.12, 0.22), Vector3(0.0, -0.88, 0.02), mane)
			_leg_pivots.append(pivot)

	func _m(c: Color, r: float, met: float = 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = r
		m.metallic = met
		return m

	func _box(p: Node3D, nm: String, sz: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
		var mi := MeshInstance3D.new()
		mi.name = nm
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos
		mi.rotation_degrees = rot
		p.add_child(mi)

	func set_mounted(active: bool) -> void:
		_mounted = active
		if not active:
			_vel = Vector3.ZERO
			velocity = Vector3.ZERO

	func get_saddle_global_transform() -> Transform3D:
		if _saddle_pivot != null:
			return _saddle_pivot.global_transform
		return Transform3D(global_basis, global_position + Vector3(0.0, 1.12, 0.0))

	func control_mounted(delta: float, move_input: Vector2, cam_yaw: float, _cam_pitch: float, is_sprinting: bool, ascend: bool, _descend: bool, takeoff: bool) -> void:
		var basis_cam := Basis(Vector3.UP, cam_yaw)
		var wish := basis_cam * Vector3(move_input.x, 0.0, move_input.y)
		wish.y = 0.0
		var max_spd := 13.5 if is_sprinting else 7.6
		if wish.length_squared() > 0.01:
			wish = wish.normalized()
			var tgt_yaw := atan2(wish.x, wish.z)
			rotation.y = lerp_angle(rotation.y, tgt_yaw, minf(1.0, delta * 9.0))
			_vel.x = lerpf(_vel.x, wish.x * max_spd, minf(1.0, delta * 7.5))
			_vel.z = lerpf(_vel.z, wish.z * max_spd, minf(1.0, delta * 7.5))
		else:
			_vel.x = lerpf(_vel.x, 0.0, minf(1.0, delta * 9.0))
			_vel.z = lerpf(_vel.z, 0.0, minf(1.0, delta * 9.0))

		var grounded := is_on_floor()
		if not grounded and _ground_cb.is_valid():
			var gy_chk := float(_ground_cb.call(global_position.x, global_position.z))
			if global_position.y <= gy_chk + 0.35 and _vel.y <= 0.15:
				grounded = true

		if (takeoff or ascend) and grounded:
			_vel.y = 8.4
			if SoundManager != null and SoundManager.has_method("play_jump"):
				SoundManager.play_jump()
		elif not grounded:
			_vel.y -= 21.0 * delta
		else:
			_vel.y = -0.2

		velocity = _vel
		move_and_slide()
		if _ground_cb.is_valid():
			var gy := float(_ground_cb.call(global_position.x, global_position.z))
			if global_position.y < gy and _vel.y <= 0.0:
				global_position.y = gy
				if velocity.y < 0.0:
					velocity.y = 0.0
		_vel = velocity

		var hspd := Vector2(_vel.x, _vel.z).length()
		if not is_on_floor() and _vel.y > 0.5:
			# Expressive rearing jump arc pitch
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, -0.22, minf(1.0, delta * 10.0))
		elif not is_on_floor() and _vel.y < -0.5:
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.16, minf(1.0, delta * 8.0))
		else:
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, minf(1.0, delta * 10.0))
		if hspd > 0.4:
			_stride_phase += delta * (4.5 + hspd * 0.95)
			var swing := clampf(hspd / 12.0, 0.18, 0.85)
			if _leg_pivots.size() == 4:
				_leg_pivots[0].rotation.x = sin(_stride_phase) * swing
				_leg_pivots[1].rotation.x = -sin(_stride_phase) * swing
				_leg_pivots[2].rotation.x = -sin(_stride_phase + 0.5) * swing
				_leg_pivots[3].rotation.x = sin(_stride_phase + 0.5) * swing
			_body_pivot.position.y = absf(sin(_stride_phase)) * (0.11 if is_sprinting else 0.05)
			_head_pivot.rotation.x = sin(_stride_phase * 0.5) * 0.08
		else:
			for lp in _leg_pivots:
				lp.rotation.x = lerpf(lp.rotation.x, 0.0, minf(1.0, delta * 10.0))
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.0, minf(1.0, delta * 10.0))

	func _process(delta: float) -> void:
		if not _mounted and _head_pivot != null:
			_idle_t += delta
			_head_pivot.rotation.x = sin(_idle_t * 1.1) * 0.06


func _build_flemish_warhorse(parent: Node3D) -> void:
	var hx := 32.0
	var hz := 24.0
	var horse := FlemishWarhorse3D.new()
	horse.setup_horse(Callable(TerrainMath, "sample_ground_y"))
	horse.position = Vector3(hx, sample_ground_y(hx, hz), hz)
	horse.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	parent.add_child(horse)
	horse_mount_node = horse


# ---------------------------------------------------------------------------
# Dynamic Mill Wheel & Windmill Sails (Real AnimatableBody3D Colliders)
# ---------------------------------------------------------------------------

func _make_hollow_walkin_collider(bldg: Node3D, sz: Vector3, door_w: float, door_h: float, door_z_sign: float) -> void:
	# Strip solid proxy StaticBody3D so players walk cleanly through the PushDoor3D into the Water-Mill Hall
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
	# Floor & upper loft/roof
	_add_col_box(hall, Vector3(sz.x, floor_h, sz.z), Vector3(0.0, floor_h * 0.5, 0.0))
	_add_col_box(hall, Vector3(sz.x, sz.y - 3.6, sz.z), Vector3(0.0, 3.6 + (sz.y - 3.6) * 0.5, 0.0))
	# Side walls (-X, +X) & solid back wall (-door_z_sign * Z)
	_add_col_box(hall, Vector3(t, 3.6, sz.z), Vector3(-hx + t * 0.5, 1.8, 0.0))
	_add_col_box(hall, Vector3(t, 3.6, sz.z), Vector3(hx - t * 0.5, 1.8, 0.0))
	_add_col_box(hall, Vector3(sz.x, 3.6, t), Vector3(0.0, 1.8, -door_z_sign * (hz - t * 0.5)))
	# Split doorway front wall (door_z_sign * Z): left jamb, right jamb, and header lintel
	var jamb_w := maxf(0.4, (sz.x - door_w) * 0.5)
	var front_z := door_z_sign * (hz - t * 0.5)
	_add_col_box(hall, Vector3(jamb_w, 3.6, t), Vector3(-(door_w * 0.5 + jamb_w * 0.5), 1.8, front_z))
	_add_col_box(hall, Vector3(jamb_w, 3.6, t), Vector3((door_w * 0.5 + jamb_w * 0.5), 1.8, front_z))
	var lintel_h := maxf(0.3, 3.6 - (floor_h + door_h))
	_add_col_box(hall, Vector3(door_w, lintel_h, t), Vector3(0.0, floor_h + door_h + lintel_h * 0.5, front_z))


func _add_col_box(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	body.add_child(cs)


func _attach_watermill_wheel(wm: Node3D) -> void:
	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")

	watermill_wheel_pivot = AnimatableBody3D.new()
	watermill_wheel_pivot.name = "WatermillWheelPivot"
	watermill_wheel_pivot.sync_to_physics = true
	watermill_wheel_pivot.position = Vector3(0.0, 0.65, 4.10)
	wm.add_child(watermill_wheel_pivot)

	_add_cyl_part(watermill_wheel_pivot, "WheelAxle", 0.24, 0.24, 2.2, Vector3(0.0, 0.0, -0.35), mat_dark, Vector3(90.0, 0.0, 0.0))
	for i in range(4):
		var ang := i * 45.0
		# Terminate spokes cleanly inside the inner rim (r=1.68) with narrower depth so zero bucket Z-fight!
		_add_box_part(watermill_wheel_pivot, "Spoke_%d" % i, Vector3(3.32, 0.16, 0.24 + float(i) * 0.045), Vector3.ZERO, mat_oak, Vector3(0.0, 0.0, ang))
	for i in range(8):
		var ang_deg := i * 45.0
		var a := deg_to_rad(ang_deg)
		var bpos := Vector3(cos(a) * 1.92, sin(a) * 1.92, 0.0)
		_add_box_part(watermill_wheel_pivot, "Bucket_%d" % i, Vector3(0.46, 0.15, 0.72), bpos, mat_dark, Vector3(0.0, 0.0, ang_deg))
	for rz in [-0.28, 0.28]:
		var rim_mi := MeshInstance3D.new()
		rim_mi.name = "WheelRim"
		var tm := TorusMesh.new()
		tm.inner_radius = 1.68
		tm.outer_radius = 1.90
		tm.rings = 24
		tm.ring_segments = 10
		rim_mi.mesh = tm
		rim_mi.material_override = mat_dark
		rim_mi.position = Vector3(0.0, 0.0, rz)
		rim_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		watermill_wheel_pivot.add_child(rim_mi)


func _attach_windmill_sails(mill: Node3D) -> void:
	var mat_oak: Material = proc_materials.get_material("timber")
	var mat_dark: Material = proc_materials.get_material("timber_dark")
	var mat_sail: Material = proc_materials.get_material("sail")

	windmill_sails_pivot = AnimatableBody3D.new()
	windmill_sails_pivot.name = "WindmillSailsPivot"
	windmill_sails_pivot.sync_to_physics = true
	windmill_sails_pivot.position = Vector3(0.0, 9.4, 3.50)
	mill.add_child(windmill_sails_pivot)

	_add_cyl_part(windmill_sails_pivot, "Hub", 0.38, 0.38, 0.9, Vector3.ZERO, mat_dark, Vector3(90.0, 0.0, 0.0))
	for i in range(4):
		var arm_deg := i * 90.0 + 22.0
		var z_off := float(i) * 0.055
		var arm_rad := deg_to_rad(arm_deg)
		var dir_x := -sin(arm_rad)
		var dir_y := cos(arm_rad)
		_add_box_part(windmill_sails_pivot, "Spar_%d" % i, Vector3(0.18, 7.6, 0.16),
			Vector3(dir_x * 3.8, dir_y * 3.8, z_off), mat_dark, Vector3(0.0, 0.0, arm_deg))
		_add_box_part(windmill_sails_pivot, "SailCloth_%d" % i, Vector3(1.18, 5.8, 0.06),
			Vector3(cos(arm_rad) * 0.68 + dir_x * 4.1, sin(arm_rad) * 0.68 + dir_y * 4.1, z_off + 0.12), mat_sail, Vector3(0.0, 0.0, arm_deg))


# ---------------------------------------------------------------------------
# Interactive Physics Props (Crates, Barrels, Oil Barrels, Powder Kegs, Hay)
# ---------------------------------------------------------------------------

func _spawn_physics_props() -> void:
	var raw := [
		# Crossroads Square & Tavern porch
		["crate", 22.5, 11.2, 14.0, 0.02], ["crate", 22.5, 11.2, 28.0, 0.78],
		["barrel", 21.8, 9.8, 12.0, 0.02], ["barrel", 20.6, 10.2, 55.0, 0.02],
		["keg", 24.5, -8.5, 0.0, 0.02], ["oil_barrel", 28.2, -8.8, 20.0, 0.02],
		["crate", 31.2, -6.5, -18.0, 0.02], ["barrel", 34.8, 12.5, 42.0, 0.02],
		["hay_bale", 36.2, -17.5, 12.0, 0.02], ["hay_bale", 38.0, -17.2, 16.0, 0.02],
		["keg", 43.2, 23.8, 0.0, 0.02], ["barrel", 41.5, 22.6, 30.0, 0.02],
		["crate", 49.5, 8.5, 18.0, 0.02], ["oil_barrel", 48.2, 2.5, 0.0, 0.02],
		# Campfire & mooring
		["barrel", 16.2, 28.5, 10.0, 0.02], ["crate", 19.6, 28.0, -24.0, 0.02],
		["barrel", 13.4, 21.4, 32.0, 0.02],
		# Quarry Warehouse Crane Yard
		["crate", 46.8, -32.2, 12.0, 0.02], ["crate", 46.8, -32.2, 22.0, 0.78],
		["oil_barrel", 45.2, -34.0, 0.0, 0.02], ["keg", 48.2, -36.5, 0.0, 0.02],
		["barrel", 43.2, -41.0, 48.0, 0.02],
		# Blood-Barge Quay
		["crate", 35.4, -81.5, 8.0, 0.02], ["barrel", 34.6, -86.5, 34.0, 0.02],
		["keg", 32.2, -82.0, 0.0, 0.02], ["oil_barrel", 32.8, -86.8, 0.0, 0.02],
		# Homestead Water-Mill & Barn
		["hay_bale", -65.0, 12.0, 8.0, 0.02], ["hay_bale", -66.8, 12.4, -6.0, 0.02],
		["hay_bale", -65.8, 12.2, 4.0, 0.78], ["barrel", -52.5, 19.5, 16.0, 0.02],
		["crate", -50.8, 20.0, 28.0, 0.02],
		# SW Smuggler's Quay
		["barrel", -50.5, 86.8, 22.0, 0.02], ["keg", -48.5, 89.2, 0.0, 0.02],
		["crate", -53.2, 88.6, -15.0, 0.02],
		# Ridge Windmill
		["hay_bale", 87.5, 98.5, 28.0, 0.02], ["barrel", 89.2, 99.8, 10.0, 0.02],
	]
	_prop_spawns.clear()
	for r in raw:
		var px := float(r[1])
		var pz := float(r[2])
		var gy := 0.90 if (px >= 28.5 and px <= 40.0 and pz >= -90.0 and pz <= -78.0) else sample_ground_y(px, pz)
		if px >= -56.0 and px <= -36.5 and absf(pz - 88.0) < 2.2:
			gy = 0.67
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

	var mat_hay := _make_flat_mat("HayBaleStraw", Color(0.76, 0.62, 0.26), 0.95, 0.0)
	var mat_oil := _make_flat_mat("OilBarrelTar", Color(0.18, 0.14, 0.12), 0.62, 0.08)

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
			rb.mass = 8.0
			var hb := BoxShape3D.new()
			hb.size = Vector3(1.28, 0.74, 0.84)
			cs.shape = hb
			cs.position = Vector3(0.0, 0.37, 0.0)
			rb.add_child(cs)
			var hmi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.28, 0.74, 0.84)
			hmi.mesh = bm
			hmi.material_override = mat_hay
			hmi.position = Vector3(0.0, 0.37, 0.0)
			rb.add_child(hmi)

		world_root.add_child(rb)
		physics_props.append(rb)


func _tint_subtree_material(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for ch in node.get_children():
		_tint_subtree_material(ch, mat)


func _offset_mesh_named(node: Node, substr: String, delta_pos: Vector3) -> void:
	if node is MeshInstance3D and str(node.name).to_lower().find(substr) != -1:
		(node as MeshInstance3D).position += delta_pos
	for ch in node.get_children():
		_offset_mesh_named(ch, substr, delta_pos)


func _mark_zfight_ignore_subtree(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).set_meta("zfight_ignore", true)
	for ch in node.get_children():
		_mark_zfight_ignore_subtree(ch)


# ---------------------------------------------------------------------------
# Spatial Audio Emitters
# ---------------------------------------------------------------------------

func _build_spatial_audio_emitters() -> void:
	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return
	var sm: Node = (ml as SceneTree).root.get_node_or_null("SoundManager")
	if sm == null:
		return
	var eroot := Node3D.new()
	eroot.name = "SpatialAudioEmitters"
	world_root.add_child(eroot)
	for cpos in [Vector3(1.0, -0.25, 6.0), Vector3(23.5, -0.25, -84.0), Vector3(-34.0, -0.25, 88.0)]:
		sm.spawn_spatial_loop_3d("amb_loop_canal_lap_3d", eroot, cpos, -8.5, 22.0, 3.8, "Ambience")
	sm.spawn_spatial_loop_3d("amb_loop_watermill_3d", eroot, Vector3(-48.5, 1.2, 14.0), -5.0, 26.0, 4.2, "Ambience")


# ---------------------------------------------------------------------------
# Shared Geometry Helpers
# ---------------------------------------------------------------------------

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


func _add_static_box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material, cast_sh: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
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


func _add_static_cyl(parent: Node3D, cname: String, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, cast_sh: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = cname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 10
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


func _add_collider_only_box(parent: Node3D, cname: String, size: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.name = cname
	sb.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)


func _add_box_part(body: CollisionObject3D, bname: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.name = bname
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)


func _add_cyl_part(body: CollisionObject3D, cname: String, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.name = cname
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(r_top, r_bot)
	sh.height = height
	cs.shape = sh
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)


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
			Vector3(pt.x, sample_ground_y(pt.x, pt.y) + 0.56, pt.y), mat_dark, true)
	for i in range(n_posts - 1):
		var a := p0.lerp(p1, float(i) / float(n_posts - 1))
		var b := p0.lerp(p1, float(i + 1) / float(n_posts - 1))
		var mid := (a + b) * 0.5
		var seg_len := a.distance_to(b)
		var yaw := rad_to_deg(atan2(b.x - a.x, b.y - a.y))
		var my := sample_ground_y(mid.x, mid.y)
		_add_static_box(parent, "FenceRailHi", Vector3(0.08, 0.12, seg_len - 0.14),
			Vector3(mid.x, my + 0.96, mid.y), mat_oak, false, Vector3(0.0, yaw, 0.0))
		_add_static_box(parent, "FenceRailLo", Vector3(0.08, 0.12, seg_len - 0.14),
			Vector3(mid.x, my + 0.52, mid.y), mat_oak, false, Vector3(0.0, yaw, 0.0))


func _add_chimney_smoke(parent: Node3D, local_pos: Vector3) -> void:
	var smoke := CPUParticles3D.new()
	smoke.position = local_pos
	smoke.amount = 12
	smoke.lifetime = 3.8
	smoke.direction = Vector3(0.22, 1.0, -0.14).normalized()
	smoke.spread = 16.0
	smoke.initial_velocity_min = 0.55
	smoke.initial_velocity_max = 1.05
	smoke.gravity = Vector3(0.18, 0.14, -0.08)
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.42))
	sc.add_point(Vector2(0.45, 1.10))
	sc.add_point(Vector2(1.0, 2.00))
	smoke.scale_amount_curve = sc
	var grad := Gradient.new()
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(0.78, 0.76, 0.72, 0.0))
	grad.add_point(0.18, Color(0.78, 0.76, 0.72, 0.26))
	grad.add_point(0.62, Color(0.74, 0.72, 0.68, 0.12))
	grad.set_offset(grad.get_point_count() - 1, 1.0)
	grad.set_color(grad.get_point_count() - 1, Color(0.72, 0.70, 0.66, 0.0))
	smoke.color_ramp = grad

	var qm := QuadMesh.new()
	qm.size = Vector2(0.84, 0.84)
	var sm_mat := StandardMaterial3D.new()
	sm_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	sm_mat.albedo_texture = _get_soft_smoke_tex()
	sm_mat.vertex_color_use_as_albedo = true
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm_mat.billboard_keep_scale = true
	qm.material = sm_mat
	smoke.mesh = qm
	parent.add_child(smoke)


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
