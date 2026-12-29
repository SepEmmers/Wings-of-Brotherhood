class_name Village3DProceduralTrees
extends RefCounted

## Procedural multi-species Medieval Flanders tree & bush generator for Godot 4.3 Forward+.
## Builds reusable seeded LOD0/LOD1 ArrayMesh pools for Flemish Oaks, Canal Pollard Willows,
## Lombardy Poplars, Silver Birches, and Hawthorn Bushes with flared roots, parallel-transport
## curved branches, transferred sphere/hemisphere canopy normals, BACKLIGHT translucency, and
## spatially-chunked (32x32m) MultiMeshInstance3D LOD rings (LOD0 -> LOD1 -> Distant Impostor)
## paired with 2-triangle SHADOWS_ONLY upright shadow impostors (zero 3D tree shadow raster cost!).

const TreeCanopyShader := preload("res://assets/shaders/foliage/tree_canopy.gdshader")
const FoliageMeshLib := preload("res://scripts/foliage/FoliageMeshLibrary.gd")
const ChunkedTreeSpawnerScript := preload("res://scripts/foliage/ChunkedTreeSpawner3D.gd")

const VARIANT_COUNTS := {
	"oak": 4,
	"willow": 3,
	"poplar": 3,
	"birch": 3,
	"bush": 3,
}

const SPECIES_IMPOSTOR_DIMS := {
	"oak": Vector2(7.6, 8.8),
	"willow": Vector2(7.8, 7.6),
	"poplar": Vector2(4.4, 12.6),
	"birch": Vector2(5.6, 9.8),
}

static var _shared_variant_pool: Dictionary = {}
static var _shared_mats: Dictionary = {}

var _variant_pool: Dictionary = {}
var _bark_mat_std: StandardMaterial3D = null
var _bark_mat_birch: StandardMaterial3D = null
var _leaf_mat_oak: ShaderMaterial = null
var _leaf_mat_willow: ShaderMaterial = null
var _leaf_mat_bush: ShaderMaterial = null
var _pool_build_state: Dictionary = {}


static func clear_shared_pool() -> void:
	_shared_variant_pool.clear()
	_shared_mats.clear()


func begin_chunked_variant_pool(loader) -> void:
	_pool_build_state.clear()
	if not _variant_pool.is_empty():
		return
	if not _shared_variant_pool.is_empty():
		_ensure_materials(loader)
		_variant_pool = _shared_variant_pool
		return
	_ensure_materials(loader)
	var tasks: Array = []
	for i in range(int(VARIANT_COUNTS["oak"])):
		tasks.append(["oak", 101 + i])
	for i in range(int(VARIANT_COUNTS["willow"])):
		tasks.append(["willow", 201 + i])
	for i in range(int(VARIANT_COUNTS["poplar"])):
		tasks.append(["poplar", 301 + i])
	for i in range(int(VARIANT_COUNTS["birch"])):
		tasks.append(["birch", 401 + i])
	for i in range(int(VARIANT_COUNTS["bush"])):
		tasks.append(["bush", 501 + i])
	# Pre-bake the 8 species impostor/shadow silhouette textures across separate slices so
	# ChunkedTreeSpawner3D never stalls 1,000ms baking all 8 on a single frame!
	for sp_imp in ["oak", "willow", "poplar", "birch"]:
		tasks.append(["imp_side", sp_imp])
		tasks.append(["imp_top", sp_imp])
	_pool_build_state = {
		"tasks": tasks,
		"idx": 0,
		"pool": {
			"oak": [],
			"willow": [],
			"poplar": [],
			"birch": [],
			"bush": [],
		},
	}


func step_chunked_variant_pool(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _pool_build_state.is_empty():
		return true
	var tasks: Array = _pool_build_state["tasks"]
	var idx: int = int(_pool_build_state["idx"])
	var pool: Dictionary = _pool_build_state["pool"]
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	while idx < tasks.size():
		var t: Array = tasks[idx]
		var sp: String = str(t[0])
		match sp:
			"oak": (pool["oak"] as Array).append(_build_oak_variant(int(t[1])))
			"willow": (pool["willow"] as Array).append(_build_willow_variant(int(t[1])))
			"poplar": (pool["poplar"] as Array).append(_build_poplar_variant(int(t[1])))
			"birch": (pool["birch"] as Array).append(_build_birch_variant(int(t[1])))
			"bush": (pool["bush"] as Array).append(_build_bush_variant(int(t[1])))
			"imp_side": FoliageMeshLib.get_tree_impostor_texture(str(t[1]), 128)
			"imp_top": FoliageMeshLib.get_tree_top_crown_texture(str(t[1]), 128)
		idx += 1
		if not sync_flush and (Time.get_ticks_usec() - t0) >= budget_usec:
			break
	_pool_build_state["idx"] = idx
	if idx >= tasks.size():
		_variant_pool = pool
		_shared_variant_pool = pool
		_pool_build_state.clear()
		return true
	return false


func build_variant_pool(loader) -> Dictionary:
	if not _variant_pool.is_empty():
		return _variant_pool
	begin_chunked_variant_pool(loader)
	step_chunked_variant_pool(999.0, true)
	return _variant_pool


func _ensure_materials(loader) -> void:
	if _bark_mat_std == null:
		if _shared_mats.has("bark_std"):
			_bark_mat_std = _shared_mats["bark_std"]
		else:
			_bark_mat_std = loader.make_pbr_material("oak_timber", Vector3(1.0, 1.0, 1.0), 0.90, 1.25)
			_bark_mat_std.vertex_color_use_as_albedo = true
			_bark_mat_std.vertex_color_is_srgb = true
			_shared_mats["bark_std"] = _bark_mat_std

	if _bark_mat_birch == null:
		if _shared_mats.has("bark_birch"):
			_bark_mat_birch = _shared_mats["bark_birch"]
		else:
			_bark_mat_birch = StandardMaterial3D.new()
			_bark_mat_birch.vertex_color_use_as_albedo = true
			_bark_mat_birch.vertex_color_is_srgb = true
			_bark_mat_birch.roughness = 0.86
			_bark_mat_birch.metallic = 0.0
			var nrm: Texture2D = loader.load_texture("oak_timber_normal.png")
			if nrm != null:
				_bark_mat_birch.normal_enabled = true
				_bark_mat_birch.normal_texture = nrm
				_bark_mat_birch.normal_scale = 0.72
				_bark_mat_birch.uv1_scale = Vector3(1.0, 2.5, 1.0)
			_shared_mats["bark_birch"] = _bark_mat_birch

	if _leaf_mat_oak == null:
		if _shared_mats.has("leaf_oak"):
			_leaf_mat_oak = _shared_mats["leaf_oak"]
		else:
			_leaf_mat_oak = _make_canopy_shader_material(loader, "leaf_cluster_oak", 0.14, 420.0, 520.0)
			_shared_mats["leaf_oak"] = _leaf_mat_oak
	if _leaf_mat_willow == null:
		if _shared_mats.has("leaf_willow"):
			_leaf_mat_willow = _shared_mats["leaf_willow"]
		else:
			_leaf_mat_willow = _make_canopy_shader_material(loader, "leaf_cluster_ivy", 0.22, 420.0, 520.0)
			_shared_mats["leaf_willow"] = _leaf_mat_willow
	if _leaf_mat_bush == null:
		if _shared_mats.has("leaf_bush"):
			_leaf_mat_bush = _shared_mats["leaf_bush"]
		else:
			_leaf_mat_bush = _make_canopy_shader_material(loader, "leaf_cluster_oak", 0.07, 92.0, 118.0)
			_shared_mats["leaf_bush"] = _leaf_mat_bush


func _make_canopy_shader_material(loader, tex_prefix: String, sway_amp: float, fade_start: float, fade_end: float) -> ShaderMaterial:
	var smat := ShaderMaterial.new()
	smat.shader = TreeCanopyShader
	var alb: Texture2D = loader.load_texture(tex_prefix + "_albedo.png")
	if alb != null:
		smat.set_shader_parameter("tex_alb", alb)
	else:
		smat.set_shader_parameter("tex_alb", FoliageMeshLib.get_fallback_leaf_cluster_texture(128))
	smat.set_shader_parameter("alpha_scissor_threshold", 0.36)
	smat.set_shader_parameter("sway_amp", sway_amp)
	smat.set_shader_parameter("fade_start", fade_start)
	smat.set_shader_parameter("fade_end", fade_end)
	smat.set_shader_parameter("backlight_strength", 0.44)
	smat.set_shader_parameter("backlight_tint", Color(0.94, 1.0, 0.44))
	smat.set_shader_parameter("enable_uv_flutter", true)
	return smat


# ---------------------------------------------------------------------------
# Procedural Spawning (Valley Trees, Canal Willows, Windbreaks, Horizon Forest)
# ---------------------------------------------------------------------------

func classify_species(x: float, z: float, idx: int, explicit_species: String = "", use_heverlee_rules: bool = true) -> String:
	if not explicit_species.is_empty() and _variant_pool.has(explicit_species):
		return explicit_species
	if not use_heverlee_rules:
		if idx % 7 == 0:
			return "birch"
		if idx % 5 == 0:
			return "poplar"
		return "oak"
	# Natural canal edges -> iconic Flemish pollard willows (knotwilg)
	if absf(x - 16.0) < 12.2 and z > 32.0:
		return "willow"
	if absf(x - 16.0) < 10.5 and z < -12.0:
		return "willow"
	# Farmstead windbreaks & approach lanes -> tall slender Lombardy poplars
	if (x < -58.0 and z > 2.0 and z < 44.0 and (idx % 2 == 0)):
		return "poplar"
	if (x > 46.0 and x < 72.0 and z > -18.0 and z < 6.0):
		return "poplar"
	# SE Woodlot & Church Hill perimeter -> rich mixed oak & silver birch woodland
	if (x > 60.0 and z > 54.0):
		return "birch" if (idx % 3 == 1) else "oak"
	if (z < -68.0 and x > -72.0 and x < 14.0):
		return "birch" if (idx % 4 == 2 and (x < -36.0 or x > 0.0)) else "oak"
	if (idx % 7 == 0):
		return "birch"
	return "oak"


func _extra_flanders_trees() -> Array:
	# Curated canal-bank pollard willows & distant farmstead windbreak poplars
	# Carefully placed clear of ALL audit camera sightlines & roads!
	return [
		# Pollard willows lining southern canal outside stone quay decks
		[11.4, 44.0, 25.0, 0.96, "willow"],
		[11.2, 52.0, 140.0, 1.04, "willow"],
		[21.6, 48.0, 75.0, 1.02, "willow"],
		[21.8, 60.0, 210.0, 0.98, "willow"],
		[11.2, 71.0, 310.0, 1.08, "willow"],
		[21.6, 76.0, 52.0, 0.95, "willow"],
		[11.4, 106.0, 165.0, 1.05, "willow"],
		[21.6, 114.0, 285.0, 1.00, "willow"],
		[11.2, 124.0, 95.0, 1.12, "willow"],
		[21.8, 128.0, 220.0, 1.02, "willow"],
		# Northern natural canal bank pollard willows
		[11.4, -36.0, 42.0, 0.96, "willow"],
		[21.6, -42.0, 188.0, 1.02, "willow"],
		[11.2, -58.0, 275.0, 1.06, "willow"],
		[21.6, -68.0, 112.0, 0.98, "willow"],
		[11.2, -84.0, 15.0, 1.04, "willow"],
		# Lombardy poplar windbreak along West Valley Farmstead north & west edges
		[-126.0, 8.0, 12.0, 1.08, "poplar"],
		[-127.0, 15.0, 95.0, 1.14, "poplar"],
		[-128.0, 22.0, 178.0, 1.04, "poplar"],
		[-128.5, 29.0, 255.0, 1.18, "poplar"],
		[-116.0, -16.0, 42.0, 1.05, "poplar"],
		[-106.0, -17.0, 134.0, 1.12, "poplar"],
		[-96.0, -16.5, 226.0, 1.00, "poplar"],
		# Poplars framing Windmill Ridge eastern edge
		[126.0, -34.0, 35.0, 1.10, "poplar"],
		[128.0, -26.0, 145.0, 1.18, "poplar"],
		[129.0, -18.0, 260.0, 1.04, "poplar"],
		# Extra birch & oak woodland depth in SE Woodlot
		[76.0, 62.0, 48.0, 1.05, "birch"],
		[88.0, 56.0, 162.0, 1.12, "oak"],
		[102.0, 66.0, 240.0, 1.08, "birch"],
		[106.0, 84.0, 92.0, 1.20, "oak"],
		[74.0, 96.0, 195.0, 1.10, "birch"],
		[86.0, 102.0, 280.0, 1.16, "oak"],
		[98.0, 98.0, 22.0, 1.06, "poplar"],
	]


func _sample_y(layout_owner, x: float, z: float) -> float:
	if layout_owner == null:
		return 0.0
	if layout_owner.has_method("sample_ground_y"):
		return float(layout_owner.sample_ground_y(x, z))
	if layout_owner.has_method("_y"):
		return float(layout_owner._y(x, z))
	return 0.0


func spawn_valley_trees_and_bushes(parent: Node3D, data: Dictionary, layout_owner, include_heverlee_extras: bool = true) -> Dictionary:
	build_variant_pool(layout_owner.loader)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("tree_seed", 773311))
	var use_extras := include_heverlee_extras and not bool(data.get("skip_heverlee_extras", false))

	var foliage_root := Node3D.new()
	foliage_root.name = "ProceduralTreesAndBushes"
	parent.add_child(foliage_root)

	var all_trees: Array = []
	for tr in data.get("trees", []):
		all_trees.append(tr)
	if use_extras:
		for extra in _extra_flanders_trees():
			all_trees.append(extra)

	var variant_defs: Dictionary = {}
	for sp in ["oak", "willow", "poplar", "birch"]:
		var v_list: Array = _variant_pool[sp]
		var dims: Vector2 = SPECIES_IMPOSTOR_DIMS.get(sp, Vector2(7.0, 8.6))
		var bark_mat: Material = _bark_mat_birch if sp == "birch" else _bark_mat_std
		var leaf_mat: Material = _leaf_mat_willow if sp == "willow" else _leaf_mat_oak
		for vi in range(v_list.size()):
			var v: Dictionary = v_list[vi]
			var vkey := "%s_%d" % [sp, vi]
			variant_defs[vkey] = {
				"species": sp,
				"lod0_bark": v["lod0_bark"],
				"lod0_leaf": v["lod0_leaf"],
				"lod1_bark": v["lod1_bark"],
				"lod1_leaf": v["lod1_leaf"],
				"bark_mat": bark_mat,
				"leaf_mat": leaf_mat,
				"impostor_width": dims.x,
				"impostor_height": dims.y,
				"trunk_radius": float(v["trunk_radius"]),
				"trunk_height": float(v["trunk_height"]),
			}

	var placements: Array = []
	var spawned_tree_positions: Array[Vector2] = []

	for i in range(all_trees.size()):
		var tr: Array = all_trees[i]
		var tx := float(tr[0])
		var tz := float(tr[1])
		var yaw_deg := float(tr[2])
		var sc := float(tr[3])
		var explicit_sp := str(tr[4]) if tr.size() >= 5 else ""
		var species := classify_species(tx, tz, i, explicit_sp, use_extras)
		var v_list: Array = _variant_pool[species]
		var vi := posmod(i + int(absf(tx * 1.3 + tz * 0.7)), v_list.size())

		var ty: float = _sample_y(layout_owner, tx, tz)
		var tilt_x := rng.randf_range(-0.025, 0.025)
		var tilt_z := rng.randf_range(-0.025, 0.025)
		var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
		basis = basis * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		basis = basis.scaled(Vector3.ONE * sc)
		var xf := Transform3D(basis, Vector3(tx, ty, tz))

		var tint_v := rng.randf_range(0.90, 1.12)
		placements.append({
			"key": "%s_%d" % [species, vi],
			"species": species,
			"transform": xf,
			"scale": sc,
			"color": Color(tint_v, tint_v * rng.randf_range(0.96, 1.04), tint_v * rng.randf_range(0.92, 1.02)),
		})
		spawned_tree_positions.append(Vector2(tx, tz))

	var tree_spawner = ChunkedTreeSpawnerScript.new()
	tree_spawner.name = "ChunkedValleyTrees"
	tree_spawner.chunk_size = 32.0
	tree_spawner.mega_chunk_size = 128.0
	tree_spawner.lod0_end = 82.0
	tree_spawner.lod1_end = 158.0
	tree_spawner.impostor_end = 520.0
	tree_spawner.lod_fade_margin = 8.0
	tree_spawner.shadow_max_distance = 160.0
	tree_spawner.visibility_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	tree_spawner.enable_shadow_impostors = true
	tree_spawner.enable_distant_impostors = true
	foliage_root.add_child(tree_spawner)

	var t_stats := tree_spawner.build_from_placements(placements, variant_defs, true, true)
	var tree_count := int(t_stats.get("trees", 0))
	var batch_count := int(t_stats.get("batches", 0))

	# Valley Bushes (spatially chunked 32x32m, cast_shadow = OFF, canopy shader with BACKLIGHT)
	var bush_chunks: Dictionary = {} # "cix_ciz_vi" -> { "tfs": [], "vi": int, "sum": Vector3 }
	var bush_count := 0
	var all_bushes: Array = []
	for bs in data.get("bushes", []):
		all_bushes.append(bs)
	if use_extras:
		for bi_extra in _extra_hedgerow_bushes():
			all_bushes.append(bi_extra)

	for i in range(all_bushes.size()):
		var bs: Array = all_bushes[i]
		var bx := float(bs[0])
		var bz := float(bs[1])
		var yaw_deg := float(bs[2])
		var sc := float(bs[3])
		var vi := i % 3
		var by := _sample_y(layout_owner, bx, bz) - 0.04
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3.ONE * sc), Vector3(bx, by, bz))
		var bck := "%d_%d_%d" % [int(floor(bx / 32.0)), int(floor(bz / 32.0)), vi]
		if not bush_chunks.has(bck):
			bush_chunks[bck] = {"tfs": [], "vi": vi, "sum": Vector3.ZERO}
		(bush_chunks[bck]["tfs"] as Array).append(xf)
		bush_chunks[bck]["sum"] = (bush_chunks[bck]["sum"] as Vector3) + Vector3(bx, by, bz)
		bush_count += 1

	for bck in bush_chunks.keys():
		var entry: Dictionary = bush_chunks[bck]
		var tfs: Array = entry["tfs"]
		if tfs.is_empty():
			continue
		var vi := int(entry["vi"])
		var center: Vector3 = (entry["sum"] as Vector3) / float(tfs.size())
		var local_tfs: Array = []
		for xf_v in tfs:
			var w_xf: Transform3D = xf_v
			local_tfs.append(Transform3D(w_xf.basis, w_xf.origin - center))
		var v: Dictionary = _variant_pool["bush"][vi]
		var m_b := _create_multimesh_node(
			foliage_root, "BushChunk_%s_Bark" % bck, v["lod0_bark"], _bark_mat_std,
			local_tfs, [], false, 0.0, 118.0, 0.0, 8.0
		)
		m_b.position = center
		var m_l := _create_multimesh_node(
			foliage_root, "BushChunk_%s_Leaf" % bck, v["lod0_leaf"], _leaf_mat_bush,
			local_tfs, [], false, 0.0, 118.0, 0.0, 8.0
		)
		m_l.position = center
		batch_count += 2

	return {
		"trees": tree_count,
		"bushes": bush_count,
		"batches": batch_count,
		"tree_chunks": int(t_stats.get("chunks", 0)),
		"shadow_triangles": int(t_stats.get("shadow_triangles", 0)),
		"tree_positions": spawned_tree_positions,
	}


func _extra_hedgerow_bushes() -> Array:
	return [
		# Farmstead fence-line hedgerow shrubs
		[-102.0, 48.2, 18.0, 0.92], [-96.0, 48.4, 140.0, 0.85], [-88.0, 48.0, 72.0, 0.96],
		[-120.2, 2.0, 35.0, 0.88], [-120.4, -4.0, 210.0, 0.95], [-108.0, -6.2, 110.0, 0.82],
		[-100.0, -6.4, 245.0, 0.90],
		# Canal edge shrubs south of footbridge
		[10.8, 38.0, 52.0, 0.86], [22.2, 42.5, 195.0, 0.90], [10.6, 62.0, 88.0, 0.84],
		[22.4, 68.0, 154.0, 0.94],
		# Church hill & SE woodlot undergrowth
		[-30.0, -96.0, 12.0, 0.92], [-2.0, -96.0, 165.0, 0.90], [-42.0, -108.0, 78.0, 1.02],
		[70.0, 74.0, 44.0, 1.05], [84.0, 68.0, 188.0, 0.98], [96.0, 82.0, 275.0, 1.04],
		[76.0, 90.0, 130.0, 0.96],
	]


func spawn_horizon_forest(horizon_parent: Node3D, world_builder, r_inner: float, r_outer: float, opts: Dictionary = {}) -> Dictionary:
	build_variant_pool(world_builder.loader)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.get("seed", 904210))

	var grove_count := int(opts.get("grove_count", 28))
	var g_rad_min := float(opts.get("inner_radius", 168.0))
	var g_rad_max := float(opts.get("outer_radius", 286.0))
	var hard_min := float(opts.get("hard_inner", maxf(g_rad_min - 6.0, 40.0) if opts.has("inner_radius") else 162.0))
	var hard_max := float(opts.get("hard_outer", g_rad_max + 44.0 if opts.has("outer_radius") else 330.0))
	var sample_cb: Callable = opts.get("sample_ground_cb", Callable())
	var exclude_cb: Callable = opts.get("exclude_cb", Callable())
	var has_sample_cb := sample_cb.is_valid()
	var has_exclude_cb := exclude_cb.is_valid()

	var horizon_placements: Array = []
	var count := 0

	# Organic clustered Flanders treeline trees (oaks, poplars, birches, willows) across rolling hills
	for grove_i in range(grove_count):
		var g_ang := (float(grove_i) / float(maxi(1, grove_count))) * TAU + rng.randf_range(-0.08, 0.08)
		var g_rad := rng.randf_range(g_rad_min, g_rad_max)
		var gx := cos(g_ang) * g_rad
		var gz := sin(g_ang) * g_rad
		var trees_in_grove := rng.randi_range(5, 9)
		var grove_species := "oak"
		var r_sp := rng.randf()
		if r_sp < 0.24:
			grove_species = "poplar"
		elif r_sp < 0.44:
			grove_species = "birch"

		for _t in range(trees_in_grove):
			var tx := gx + rng.randf_range(-20.0, 20.0)
			var tz := gz + rng.randf_range(-20.0, 20.0)
			if has_exclude_cb:
				if bool(exclude_cb.call(tx, tz)):
					continue
			elif absf(tx - 16.0) < 11.5:
				continue
			var d := sqrt(tx * tx + tz * tz)
			if d < hard_min or d > hard_max:
				continue
			var ty: float
			if has_sample_cb:
				ty = float(sample_cb.call(tx, tz)) - 0.35
			elif world_builder.has_method("_sample_flanders_hill_y"):
				ty = float(world_builder._sample_flanders_hill_y(tx, tz, r_inner, r_outer)) - 0.35
			else:
				ty = _sample_y(world_builder, tx, tz) - 0.35
			var sc := rng.randf_range(1.45, 2.35)
			var sp := grove_species if rng.randf() < 0.72 else "oak"
			var vi := rng.randi() % int(VARIANT_COUNTS[sp])
			var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc), Vector3(tx, ty, tz))
			var tint_v := rng.randf_range(0.88, 1.08)
			horizon_placements.append({
				"key": "%s_%d" % [sp, vi],
				"species": sp,
				"transform": xf,
				"scale": sc,
				"color": Color(tint_v, tint_v * 1.02, tint_v * 0.92),
			})
			count += 1

	var variant_defs: Dictionary = {}
	for sp in ["oak", "willow", "poplar", "birch"]:
		var v_list: Array = _variant_pool[sp]
		var dims: Vector2 = SPECIES_IMPOSTOR_DIMS.get(sp, Vector2(7.0, 8.6))
		var bark_mat: Material = _bark_mat_birch if sp == "birch" else _bark_mat_std
		for vi in range(v_list.size()):
			var v: Dictionary = v_list[vi]
			variant_defs["%s_%d" % [sp, vi]] = {
				"species": sp,
				"lod0_bark": null,
				"lod0_leaf": null,
				"lod1_bark": v["lod1_bark"],
				"lod1_leaf": v["lod1_leaf"],
				"bark_mat": bark_mat,
				"leaf_mat": _leaf_mat_oak,
				"impostor_width": dims.x,
				"impostor_height": dims.y,
				"trunk_radius": 0.0,
				"trunk_height": 0.0,
			}

	var vis_end := maxf(540.0, hard_max + 220.0)
	var horizon_spawner = ChunkedTreeSpawnerScript.new()
	horizon_spawner.name = "HorizonHLODForest"
	horizon_spawner.chunk_size = 64.0
	horizon_spawner.mega_chunk_size = 256.0
	horizon_spawner.lod0_end = 0.0
	horizon_spawner.lod1_end = 240.0
	horizon_spawner.impostor_end = vis_end
	horizon_spawner.lod_fade_margin = 14.0
	horizon_spawner.enable_shadow_impostors = false
	horizon_spawner.enable_distant_impostors = true
	horizon_parent.add_child(horizon_spawner)
	var h_stats := horizon_spawner.build_from_placements(horizon_placements, variant_defs, false, false)

	return {
		"horizon_trees": count,
		"horizon_batches": int(h_stats.get("batches", 0)),
		"horizon_mega_chunks": int(h_stats.get("hlod_mega_chunks", 0)),
	}


func _create_multimesh_node(
	parent: Node3D,
	node_name: String,
	mesh: ArrayMesh,
	mat: Material,
	transforms: Array,
	colors: Array,
	cast_shadows: bool,
	vis_begin: float,
	vis_end: float,
	margin_begin: float,
	margin_end: float
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_begin_margin = margin_begin
	mmi.visibility_range_end_margin = margin_end
	parent.add_child(mmi)
	return mmi


# ---------------------------------------------------------------------------
# Species Builders (LOD0 Detailed Branching + LOD1 Distant Simplified)
# ---------------------------------------------------------------------------

func _build_oak_variant(seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_b0 := SurfaceTool.new()
	st_b0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l0 := SurfaceTool.new()
	st_l0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b1 := SurfaceTool.new()
	st_b1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l1 := SurfaceTool.new()
	st_l1.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark_bot := Color(0.56, 0.50, 0.44)
	var bark_top := Color(0.84, 0.78, 0.70)
	var c_in := Color(0.54, 0.62, 0.44)
	var c_out := Color(0.98, 1.04, 0.80)

	var h_trunk := rng.randf_range(3.0, 3.7)
	var r_base := rng.randf_range(0.42, 0.52)
	var lean := Vector2(rng.randf_range(-0.28, 0.28), rng.randf_range(-0.28, 0.28))

	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.45, 0.0),
		Vector3(lean.x * 0.12, h_trunk * 0.28, lean.y * 0.12),
		Vector3(lean.x * 0.50, h_trunk * 0.62, lean.y * 0.50),
		Vector3(lean.x, h_trunk, lean.y),
	]
	var trunk_r: Array[float] = [r_base * 1.48, r_base * 0.96, r_base * 0.76, r_base * 0.56]
	_append_tapered_tube(st_b0, trunk_pts, trunk_r, 7, bark_bot, bark_top, 0.35)
	_append_root_buttresses(st_b0, 5, r_base * 1.05, r_base * 2.15, 0.75, bark_bot, rng)

	var crown_center := Vector3(lean.x, h_trunk + 1.85, lean.y)
	var crown_r := rng.randf_range(3.2, 3.85)

	# LOD1 simple trunk
	_append_tapered_tube(st_b1, [trunk_pts[0], trunk_pts[2], trunk_pts[3] + Vector3(0.0, 1.2, 0.0)], [r_base * 1.35, r_base * 0.74, r_base * 0.32], 5, bark_bot, bark_top, 0.35)

	var bough_count := rng.randi_range(4, 5)
	var base_ang := rng.randf_range(0.0, TAU)
	for bi in range(bough_count):
		var ang := base_ang + (float(bi) / float(bough_count)) * TAU + rng.randf_range(-0.28, 0.28)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var b_start := trunk_pts[2].lerp(trunk_pts[3], rng.randf_range(0.65, 1.0))
		var b_len := rng.randf_range(2.2, 2.95)
		var b_rise := rng.randf_range(1.45, 2.25)
		var b_mid := b_start + dir * b_len * 0.52 + Vector3(0.0, b_rise * 0.62, 0.0)
		var b_end := b_start + dir * b_len + Vector3(0.0, b_rise, 0.0)
		_append_tapered_tube(st_b0, [b_start, b_mid, b_end], [r_base * 0.42, r_base * 0.28, r_base * 0.14], 5, bark_bot.lerp(bark_top, 0.4), bark_top, 0.45)

		_append_leaf_card_cluster(st_l0, b_end, crown_center, crown_r, rng.randf_range(0.92, 1.24), 16, rng, c_in, c_out, 1.56)
		_append_leaf_card_cluster(st_l1, b_end, crown_center, crown_r, rng.randf_range(1.25, 1.62), 7, rng, c_in, c_out, 2.15)

		# Secondary sub-limbs for airy multi-tiered silhouette
		for si in range(2):
			var s_ang := ang + (0.68 if si == 0 else -0.68) + rng.randf_range(-0.18, 0.18)
			var s_dir := Vector3(cos(s_ang), 0.0, sin(s_ang))
			var s_end := b_mid + s_dir * rng.randf_range(1.05, 1.55) + Vector3(0.0, rng.randf_range(0.65, 1.35), 0.0)
			_append_tapered_tube(st_b0, [b_mid, s_end], [r_base * 0.22, r_base * 0.09], 4, bark_top, bark_top, 0.5)
			_append_leaf_card_cluster(st_l0, s_end, crown_center, crown_r, rng.randf_range(0.76, 1.04), 10, rng, c_in, c_out, 1.42)

	# Upper central crown dome
	var top_end := trunk_pts[3] + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(2.4, 3.0), rng.randf_range(-0.25, 0.25))
	_append_tapered_tube(st_b0, [trunk_pts[3], trunk_pts[3].lerp(top_end, 0.55) + Vector3(0.18, 0.0, -0.14), top_end], [r_base * 0.44, r_base * 0.26, r_base * 0.12], 5, bark_top, bark_top, 0.45)
	_append_leaf_card_cluster(st_l0, top_end, crown_center, crown_r, 1.24, 20, rng, c_in, c_out, 1.62)
	_append_leaf_card_cluster(st_l1, top_end, crown_center, crown_r, 1.68, 10, rng, c_in, c_out, 2.20)

	return {
		"lod0_bark": st_b0.commit(),
		"lod0_leaf": st_l0.commit(),
		"lod1_bark": st_b1.commit(),
		"lod1_leaf": st_l1.commit(),
		"trunk_radius": r_base * 1.15,
		"trunk_height": h_trunk + 0.6,
		"species": "oak",
	}


func _build_willow_variant(seed_val: int) -> Dictionary:
	# Iconic Flemish Pollard Willow (knotwilg): gnarled stout trunk -> swollen crown knot -> arching willow fronds
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_b0 := SurfaceTool.new()
	st_b0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l0 := SurfaceTool.new()
	st_l0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b1 := SurfaceTool.new()
	st_b1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l1 := SurfaceTool.new()
	st_l1.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark_bot := Color(0.50, 0.50, 0.42)
	var bark_top := Color(0.76, 0.74, 0.62)
	var c_in := Color(0.54, 0.66, 0.52)
	var c_out := Color(0.88, 1.02, 0.80)

	var h_knot := rng.randf_range(2.1, 2.55)
	var r_base := rng.randf_range(0.38, 0.46)
	var lean := Vector2(rng.randf_range(-0.32, 0.32), rng.randf_range(-0.32, 0.32))
	var knot_pos := Vector3(lean.x, h_knot, lean.y)

	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.45, 0.0),
		Vector3(lean.x * 0.25, h_knot * 0.35, lean.y * 0.25),
		Vector3(lean.x * 0.72, h_knot * 0.78, lean.y * 0.72),
		knot_pos,
		knot_pos + Vector3(0.0, 0.32, 0.0),
	]
	var trunk_r: Array[float] = [r_base * 1.42, r_base * 0.94, r_base * 0.84, r_base * 1.24, r_base * 0.88]
	_append_tapered_tube(st_b0, trunk_pts, trunk_r, 7, bark_bot, bark_top, 0.38)
	_append_root_buttresses(st_b0, 5, r_base * 0.95, r_base * 1.85, 0.65, bark_bot, rng)
	_append_tapered_tube(st_b1, [trunk_pts[0], knot_pos], [r_base * 1.32, r_base * 1.05], 5, bark_bot, bark_top, 0.4)

	var crown_center := knot_pos + Vector3(0.0, 1.55, 0.0)
	var crown_r := 2.95
	var shoots := rng.randi_range(7, 9)
	for si in range(shoots):
		var ang := (float(si) / float(shoots)) * TAU + rng.randf_range(-0.22, 0.22)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var s_len := rng.randf_range(1.8, 2.5)
		var s_h := rng.randf_range(1.6, 2.35)
		var p0 := knot_pos + dir * 0.22
		var p1 := knot_pos + dir * s_len * 0.45 + Vector3(0.0, s_h * 0.82, 0.0)
		var p2 := knot_pos + dir * s_len + Vector3(0.0, s_h * 0.52, 0.0)
		_append_tapered_tube(st_b0, [p0, p1, p2], [0.11, 0.075, 0.04], 4, bark_top, bark_top, 0.5)
		_append_leaf_card_cluster(st_l0, p1.lerp(p2, 0.65), crown_center, crown_r, rng.randf_range(1.20, 1.60), 13, rng, c_in, c_out, 1.52)
		if si % 2 == 0:
			_append_leaf_card_cluster(st_l1, p1.lerp(p2, 0.65), crown_center, crown_r, 1.95, 6, rng, c_in, c_out, 2.05)

	_append_leaf_card_cluster(st_l0, crown_center + Vector3(0.0, 0.55, 0.0), crown_center, crown_r, 1.85, 16, rng, c_in, c_out, 1.62)
	_append_leaf_card_cluster(st_l1, crown_center + Vector3(0.0, 0.4, 0.0), crown_center, crown_r, 2.25, 8, rng, c_in, c_out, 2.15)

	return {
		"lod0_bark": st_b0.commit(),
		"lod0_leaf": st_l0.commit(),
		"lod1_bark": st_b1.commit(),
		"lod1_leaf": st_l1.commit(),
		"trunk_radius": r_base * 1.15,
		"trunk_height": h_knot + 0.8,
		"species": "willow",
	}


func _build_poplar_variant(seed_val: int) -> Dictionary:
	# Tall columnar Belgian Lombardy Poplar framing farmsteads & windbreaks
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_b0 := SurfaceTool.new()
	st_b0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l0 := SurfaceTool.new()
	st_l0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b1 := SurfaceTool.new()
	st_b1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l1 := SurfaceTool.new()
	st_l1.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark_bot := Color(0.58, 0.56, 0.48)
	var bark_top := Color(0.84, 0.80, 0.70)
	var c_in := Color(0.56, 0.64, 0.36)
	var c_out := Color(1.06, 1.08, 0.68)

	var h_total := rng.randf_range(9.4, 11.8)
	var r_base := rng.randf_range(0.30, 0.36)
	var curve := Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.35, 0.35))

	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.45, 0.0),
		Vector3(curve.x * 0.25, h_total * 0.32, curve.y * 0.25),
		Vector3(curve.x * 0.65, h_total * 0.66, curve.y * 0.65),
		Vector3(curve.x, h_total * 0.90, curve.y),
	]
	var trunk_r: Array[float] = [r_base * 1.38, r_base * 0.82, r_base * 0.52, r_base * 0.18]
	_append_tapered_tube(st_b0, trunk_pts, trunk_r, 6, bark_bot, bark_top, 0.28)
	_append_root_buttresses(st_b0, 4, r_base * 0.9, r_base * 1.65, 0.55, bark_bot, rng)
	_append_tapered_tube(st_b1, [trunk_pts[0], trunk_pts[3]], [r_base * 1.25, r_base * 0.22], 5, bark_bot, bark_top, 0.28)

	var crown_center := Vector3(curve.x * 0.6, h_total * 0.58, curve.y * 0.6)
	var crown_r := h_total * 0.45

	var tiers := 10
	for ti in range(tiers):
		var frac := float(ti) / float(tiers - 1)
		var ty := lerpf(h_total * 0.20, h_total * 0.94, frac)
		var cx := curve.x * frac
		var cz := curve.y * frac
		var spread := sin(frac * PI) * 1.45 + 0.52
		var n_cards := 14 if (ti > 0 and ti < tiers - 1) else 9
		_append_leaf_card_cluster(st_l0, Vector3(cx, ty, cz), crown_center, crown_r, spread, n_cards, rng, c_in, c_out, 1.75)
		if ti % 2 == 0 or ti == tiers - 1:
			_append_leaf_card_cluster(st_l1, Vector3(cx, ty, cz), crown_center, crown_r, spread * 1.32, 7, rng, c_in, c_out, 2.35)

	return {
		"lod0_bark": st_b0.commit(),
		"lod0_leaf": st_l0.commit(),
		"lod1_bark": st_b1.commit(),
		"lod1_leaf": st_l1.commit(),
		"trunk_radius": r_base * 1.1,
		"trunk_height": 4.2,
		"species": "poplar",
	}


func _build_birch_variant(seed_val: int) -> Dictionary:
	# Graceful Silver Birch with pale luminous cream trunk & dappled bright spring-green crown
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_b0 := SurfaceTool.new()
	st_b0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l0 := SurfaceTool.new()
	st_l0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b1 := SurfaceTool.new()
	st_b1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l1 := SurfaceTool.new()
	st_l1.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark_bot := Color(0.28, 0.25, 0.22)
	var bark_white := Color(0.90, 0.87, 0.81)
	var c_in := Color(0.58, 0.72, 0.42)
	var c_out := Color(1.06, 1.12, 0.74)

	var h_trunk := rng.randf_range(6.6, 8.2)
	var r_base := rng.randf_range(0.22, 0.28)
	var lean := Vector2(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.42, 0.42))

	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.45, 0.0),
		Vector3(lean.x * 0.14, 0.85, lean.y * 0.14),
		Vector3(lean.x * 0.45, h_trunk * 0.48, lean.y * 0.45),
		Vector3(lean.x * 0.85, h_trunk * 0.76, lean.y * 0.85),
		Vector3(lean.x, h_trunk, lean.y),
	]
	var trunk_r: Array[float] = [r_base * 1.35, r_base * 0.92, r_base * 0.68, r_base * 0.42, r_base * 0.14]
	_append_tapered_tube(st_b0, trunk_pts, trunk_r, 6, bark_bot, bark_white, 0.35)
	_append_tapered_tube(st_b1, [trunk_pts[0], trunk_pts[2], trunk_pts[4]], [r_base * 1.25, r_base * 0.66, r_base * 0.16], 5, bark_bot, bark_white, 0.35)

	var crown_center := Vector3(lean.x * 0.78, h_trunk * 0.72, lean.y * 0.78)
	var crown_r := 2.75

	for bi in range(7):
		var ang := (float(bi) / 7.0) * TAU + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var t_frac := rng.randf_range(0.38, 0.88)
		var b0 := trunk_pts[2].lerp(trunk_pts[4], t_frac)
		var b1 := b0 + dir * rng.randf_range(1.15, 1.85) + Vector3(0.0, rng.randf_range(0.85, 1.55), 0.0)
		_append_tapered_tube(st_b0, [b0, b1], [r_base * 0.34, r_base * 0.10], 4, bark_white, bark_white, 0.4)
		_append_leaf_card_cluster(st_l0, b1, crown_center, crown_r, rng.randf_range(1.25, 1.65), 14, rng, c_in, c_out, 1.55)
		if bi % 2 == 0:
			_append_leaf_card_cluster(st_l1, b1, crown_center, crown_r, 1.95, 7, rng, c_in, c_out, 2.05)

	_append_leaf_card_cluster(st_l0, trunk_pts[4] + Vector3(0.0, 0.25, 0.0), crown_center, crown_r, 1.55, 14, rng, c_in, c_out, 1.55)
	_append_leaf_card_cluster(st_l1, trunk_pts[4] + Vector3(0.0, 0.20, 0.0), crown_center, crown_r, 2.15, 8, rng, c_in, c_out, 2.15)

	return {
		"lod0_bark": st_b0.commit(),
		"lod0_leaf": st_l0.commit(),
		"lod1_bark": st_b1.commit(),
		"lod1_leaf": st_l1.commit(),
		"trunk_radius": r_base * 1.15,
		"trunk_height": 3.8,
		"species": "birch",
	}


func _build_bush_variant(seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new()
	st_l.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark_col := Color(0.50, 0.44, 0.36)
	var c_in := Color(0.46, 0.56, 0.38)
	var c_out := Color(0.92, 1.00, 0.72)
	if seed_val == 503:
		c_out = Color(1.06, 1.04, 0.86) # sunlit hawthorn tip hint

	var crown_center := Vector3(0.0, 0.58, 0.0)
	var crown_r := 1.15
	for i in range(4):
		var a := (float(i) / 4.0) * TAU + rng.randf_range(-0.3, 0.3)
		var p_end := Vector3(cos(a) * 0.42, rng.randf_range(0.52, 0.82), sin(a) * 0.42)
		_append_tapered_tube(st_b, [Vector3(0.0, -0.1, 0.0), p_end], [0.065, 0.025], 4, bark_col, bark_col, 0.5)
		_append_leaf_card_cluster(st_l, p_end, crown_center, crown_r, rng.randf_range(0.55, 0.78), 5, rng, c_in, c_out, 0.72)

	_append_leaf_card_cluster(st_l, Vector3(0.0, 0.68, 0.0), crown_center, crown_r, 0.72, 6, rng, c_in, c_out, 0.76)

	var b_mesh := st_b.commit()
	var l_mesh := st_l.commit()
	return {
		"lod0_bark": b_mesh,
		"lod0_leaf": l_mesh,
		"lod1_bark": b_mesh,
		"lod1_leaf": l_mesh,
		"trunk_radius": 0.45,
		"trunk_height": 0.9,
		"species": "bush",
	}


# ---------------------------------------------------------------------------
# Low-level Geometry Primitives (Parallel-Transport Tubes, Roots, Hemisphere Leaf Cards)
# ---------------------------------------------------------------------------

func _append_tapered_tube(
	st: SurfaceTool,
	points: Array[Vector3],
	radii: Array[float],
	segs: int,
	col_bot: Color,
	col_top: Color,
	uv_v_scale: float
) -> void:
	if points.size() < 2:
		return
	var rings: Array = []
	var prev_n := Vector3.RIGHT
	var v_acc := 0.0

	for i in range(points.size()):
		var p := points[i]
		var t_vec: Vector3
		if i == 0:
			t_vec = (points[1] - points[0]).normalized()
		elif i == points.size() - 1:
			t_vec = (points[i] - points[i - 1]).normalized()
		else:
			t_vec = (points[i + 1] - points[i - 1]).normalized()
			v_acc += points[i].distance_to(points[i - 1])
		if i == points.size() - 1:
			v_acc += points[i].distance_to(points[i - 1])

		if absf(t_vec.dot(prev_n)) > 0.94:
			prev_n = Vector3.FORWARD if absf(t_vec.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var side := t_vec.cross(prev_n).normalized()
		var fwd := side.cross(t_vec).normalized()
		prev_n = fwd

		var frac := float(i) / float(points.size() - 1)
		var col := col_bot.lerp(col_top, frac)
		var rad := radii[i]
		var ring: Array = []
		for s in range(segs + 1):
			var u := float(s) / float(segs)
			var ang := u * TAU
			var radial := fwd * cos(ang) + side * sin(ang)
			ring.append([p + radial * rad, radial, Vector2(u * 1.4, v_acc * uv_v_scale), col])
		rings.append(ring)

	for i in range(rings.size() - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for s in range(segs):
			var a = r0[s]
			var b = r0[s + 1]
			var c = r1[s + 1]
			var d = r1[s]
			# Clockwise outward winding in Godot 4 right-handed coordinates so trunks never render inside-out
			for v in [a, c, b, a, d, c]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.set_color(v[3])
				st.add_vertex(v[0])


func _append_root_buttresses(
	st: SurfaceTool,
	count: int,
	r_inner: float,
	r_outer: float,
	height: float,
	bark_col: Color,
	rng: RandomNumberGenerator
) -> void:
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + rng.randf_range(-0.24, 0.24)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var pts: Array[Vector3] = [
			dir * (r_inner * 0.45) + Vector3(0.0, height, 0.0),
			dir * (r_inner * 1.05) + Vector3(0.0, height * 0.26, 0.0),
			dir * r_outer + Vector3(0.0, -0.45, 0.0),
		]
		var rads: Array[float] = [r_inner * 0.34, r_inner * 0.28, r_inner * 0.14]
		_append_tapered_tube(st, pts, rads, 4, bark_col.darkened(0.18), bark_col.darkened(0.28), 0.4)


func _append_leaf_card_cluster(
	st: SurfaceTool,
	center: Vector3,
	crown_center: Vector3,
	crown_radius: float,
	cluster_radius: float,
	card_count: int,
	rng: RandomNumberGenerator,
	col_inner: Color,
	col_outer: Color,
	card_size_base: float
) -> void:
	for _i in range(card_count):
		var offset := Vector3(
			rng.randf_range(-1.0, 1.0),
			rng.randf_range(-0.62, 0.85),
			rng.randf_range(-1.0, 1.0)
		)
		if offset.length() > 1.0:
			offset = offset.normalized() * rng.randf_range(0.25, 1.0)
		var pos := center + offset * cluster_radius

		# Hemisphere/radial lighting normal prevents harsh flat black card undersides!
		var out_dir := (pos - crown_center)
		if out_dir.length_squared() < 0.001:
			out_dir = Vector3.UP
		else:
			out_dir = out_dir.normalized()
		var nrm := (out_dir * 0.62 + Vector3.UP * 0.38).normalized()

		# AO gradient from deep inner canopy -> warm sunlit outer/upper edge
		var r_frac := clampf((pos - crown_center).length() / maxf(crown_radius, 0.1), 0.0, 1.0)
		var h_frac := clampf(((pos.y - crown_center.y) / maxf(crown_radius, 0.1)) * 0.5 + 0.5, 0.0, 1.0)
		var lit_t := clampf(r_frac * 0.55 + h_frac * 0.45, 0.0, 1.0)
		var col := col_inner.lerp(col_outer, lit_t)

		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		basis = basis * Basis(Vector3.RIGHT, rng.randf_range(-0.85, 0.85))
		basis = basis * Basis(Vector3.FORWARD, rng.randf_range(-0.55, 0.55))

		var hs := card_size_base * rng.randf_range(0.76, 1.24) * 0.5
		var fold := hs * 0.24 # V-fold gives real volumetric depth from side angles!

		var p_bl := pos + basis * Vector3(-hs, -hs, fold)
		var p_bm := pos + basis * Vector3(0.0, -hs, -fold * 0.3)
		var p_br := pos + basis * Vector3(hs, -hs, fold)
		var p_tl := pos + basis * Vector3(-hs, hs, fold)
		var p_tm := pos + basis * Vector3(0.0, hs, -fold * 0.3)
		var p_tr := pos + basis * Vector3(hs, hs, fold)

		# Left half quad (UV 0..0.5)
		for v in [
			[p_bl, Vector2(0.0, 1.0)], [p_bm, Vector2(0.5, 1.0)], [p_tm, Vector2(0.5, 0.0)],
			[p_bl, Vector2(0.0, 1.0)], [p_tm, Vector2(0.5, 0.0)], [p_tl, Vector2(0.0, 0.0)],
		]:
			st.set_normal(nrm)
			st.set_color(col)
			st.set_uv(v[1])
			st.add_vertex(v[0])
		# Right half quad (UV 0.5..1.0)
		for v in [
			[p_bm, Vector2(0.5, 1.0)], [p_br, Vector2(1.0, 1.0)], [p_tr, Vector2(1.0, 0.0)],
			[p_bm, Vector2(0.5, 1.0)], [p_tr, Vector2(1.0, 0.0)], [p_tm, Vector2(0.5, 0.0)],
		]:
			st.set_normal(nrm)
			st.set_color(col)
			st.set_uv(v[1])
			st.add_vertex(v[0])
