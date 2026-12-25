@tool
class_name ChunkedTreeSpawner3D
extends Node3D

## Flight-Ready Hierarchical Tree LOD (HLOD) & 6-Triangle Shadow Proxy Spawner (@tool & runtime).
## Inspired by @memoryfloater and GTA 6 aerial foliage optimizations:
## - Near LODs (LOD0 & LOD1): grouped into 32x32m spatial chunks (cast_shadow = OFF) for tight
##   ground-level frustum culling.
## - Distant Impostor LOD (LOD2): merged into 128x128m or 256x256m HLOD mega-chunks (1 draw call
##   per species per mega-chunk) using tightly trimmed 8-vertex silhouette hulls + Hemispherical
##   Octahedral Impostor shader with coverage-preserving mipmaps.
## - Flight-Safe Shadows: pairs each near chunk with a 6-triangle Cross-Card + Horizontal Crown Cap
##   proxy mesh set to SHADOW_CASTING_SETTING_SHADOWS_ONLY (culled past shadow_max_distance ~160m)
##   so shadows never thin into razor lines from high altitude or near-noon sun angles!

const CanopyShader := preload("res://assets/shaders/foliage/tree_canopy.gdshader")
const ShadowImpostorShader := preload("res://assets/shaders/foliage/tree_shadow_impostor.gdshader")
const DistantImpostorShader := preload("res://assets/shaders/foliage/tree_distant_impostor.gdshader")
const FoliageMeshLib := preload("res://scripts/foliage/FoliageMeshLibrary.gd")
const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")

@export_group("Hierarchical Chunking (HLOD)")
@export_range(16.0, 64.0, 4.0) var chunk_size: float = 32.0
@export_range(64.0, 256.0, 32.0) var mega_chunk_size: float = 128.0
@export var lod0_end: float = 82.0
@export var lod1_end: float = 158.0
@export var impostor_end: float = 520.0
@export var lod_fade_margin: float = 8.0
@export var shadow_max_distance: float = 160.0
@export var visibility_fade_mode: GeometryInstance3D.VisibilityRangeFadeMode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
@export var enable_shadow_impostors: bool = true
@export var enable_distant_impostors: bool = true

@export_group("Standalone Editor Scatter")
@export var world_bounds_min := Vector2(-90.0, -90.0)
@export var world_bounds_size := Vector2(180.0, 180.0)
@export_range(4, 400, 1) var scatter_count: int = 56
@export var min_tree_spacing: float = 7.5
@export var scatter_seed: int = 773311
@export var rebuild_now: bool = false:
	set(v):
		rebuild_now = false
		if v and is_inside_tree():
			rebuild_editor_forest()

var _chunks_root: Node3D = null
var _shadow_mat_cache: Dictionary = {}
var _distant_mat_cache: Dictionary = {}
var _last_stats: Dictionary = {}


func get_stats() -> Dictionary:
	return _last_stats


## Editor / fallback test scene scatter using procedural tree LODs + 6-tri shadow proxies + HLOD impostors.
func rebuild_editor_forest(sampler = null) -> Dictionary:
	var s = sampler
	if s == null:
		s = TerrainSamplerScript.create_rolling_hills_sampler(world_bounds_size.x * 0.5)

	var fallback := FoliageMeshLib.build_fallback_tree_lods(scatter_seed)
	var bark_mat := StandardMaterial3D.new()
	bark_mat.vertex_color_use_as_albedo = true
	bark_mat.vertex_color_is_srgb = true
	bark_mat.roughness = 0.90

	var leaf_mat := ShaderMaterial.new()
	leaf_mat.shader = CanopyShader
	leaf_mat.set_shader_parameter("tex_alb", FoliageMeshLib.get_fallback_leaf_cluster_texture(128))
	leaf_mat.set_shader_parameter("backlight_strength", 0.48)
	leaf_mat.set_shader_parameter("mip_alpha_boost", 0.36)

	var variant_defs := {
		"oak_0": {
			"species": "oak",
			"lod0_bark": fallback["lod0_bark"],
			"lod0_leaf": fallback["lod0_leaf"],
			"lod1_bark": fallback["lod1_bark"],
			"lod1_leaf": fallback["lod1_leaf"],
			"bark_mat": bark_mat,
			"leaf_mat": leaf_mat,
			"impostor_width": fallback["impostor_width"],
			"impostor_height": fallback["impostor_height"],
			"trunk_radius": fallback["trunk_radius"],
			"trunk_height": fallback["trunk_height"],
		}
	}

	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed
	var placed_pts: Array[Vector2] = []
	var placements: Array = []

	for _attempt in range(scatter_count * 12):
		if placements.size() >= scatter_count:
			break
		var tx := rng.randf_range(world_bounds_min.x + 6.0, world_bounds_min.x + world_bounds_size.x - 6.0)
		var tz := rng.randf_range(world_bounds_min.y + 6.0, world_bounds_min.y + world_bounds_size.y - 6.0)
		var bio: Color = s.sample_biome(tx, tz)
		if bio.r < 0.25:
			continue
		var too_close := false
		var p2 := Vector2(tx, tz)
		for ep in placed_pts:
			if ep.distance_squared_to(p2) < min_tree_spacing * min_tree_spacing:
				too_close = true
				break
		if too_close:
			continue
		placed_pts.append(p2)
		var ty: float = s.sample_height(tx, tz)
		var sc := rng.randf_range(0.82, 1.32)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		basis = basis * Basis(Vector3.RIGHT, rng.randf_range(-0.025, 0.025))
		basis = basis.scaled(Vector3.ONE * sc)
		placements.append({
			"key": "oak_0",
			"species": "oak",
			"transform": Transform3D(basis, Vector3(tx, ty, tz)),
			"scale": sc,
			"color": Color(rng.randf_range(0.90, 1.10), rng.randf_range(0.94, 1.06), rng.randf_range(0.88, 1.04)),
		})

	return build_from_placements(placements, variant_defs, true)


## Builds Hierarchical LOD rings:
## - 32x32m near chunks for LOD0 + LOD1 (cast_shadow = OFF) + 6-tri Cross+Cap Shadow Proxies (SHADOWS_ONLY)
## - 128x128m/256x256m HLOD mega-chunks for LOD2 trimmed 8-vert Hemispherical Octahedral Impostors
func build_from_placements(
	placements: Array,
	variant_defs: Dictionary,
	create_trunk_colliders: bool = true,
	cast_shadows_for_group: bool = true
) -> Dictionary:
	_clear_chunks()

	_chunks_root = Node3D.new()
	_chunks_root.name = "TreeChunks"
	add_child(_chunks_root)

	var col_body: StaticBody3D = null
	if create_trunk_colliders:
		col_body = StaticBody3D.new()
		col_body.name = "TreeTrunkColliders"
		_chunks_root.add_child(col_body)

	# Near spatial grid (32x32m) for LOD0, LOD1 & 6-tri Shadow Proxies
	var near_chunks: Dictionary = {} # ckey -> variant_key -> Array[item]
	var near_origins: Dictionary = {} # ckey -> [sum_pos, count]
	# Mega-chunk HLOD grid (128x128m+) for distant LOD2 Hemispherical Impostors
	var mega_chunks: Dictionary = {} # mkey -> species -> { "tfs": [], "cols": [], "dims": Vector2 }
	var mega_origins: Dictionary = {} # mkey -> [sum_pos, count]

	var csize := maxf(chunk_size, 8.0)
	var msize := maxf(mega_chunk_size, csize)

	for item_v in placements:
		var item: Dictionary = item_v
		var vkey := str(item["key"])
		if not variant_defs.has(vkey):
			continue
		var vdef: Dictionary = variant_defs[vkey]
		var species := str(vdef.get("species", "oak"))
		var xf: Transform3D = item["transform"]
		var pos := xf.origin

		# 1. Near chunk bucket (32x32m)
		var cix := int(floor(pos.x / csize))
		var ciz := int(floor(pos.z / csize))
		var ckey := "%d_%d" % [cix, ciz]
		if not near_chunks.has(ckey):
			near_chunks[ckey] = {}
			near_origins[ckey] = [Vector3.ZERO, 0]
		var vbuckets: Dictionary = near_chunks[ckey]
		if not vbuckets.has(vkey):
			vbuckets[vkey] = []
		(vbuckets[vkey] as Array).append(item)
		var acc_n: Array = near_origins[ckey]
		acc_n[0] = (acc_n[0] as Vector3) + pos
		acc_n[1] = int(acc_n[1]) + 1

		# 2. HLOD Mega-chunk bucket (128x128m or 256x256m) for aerial distant impostors
		var mix := int(floor(pos.x / msize))
		var miz := int(floor(pos.z / msize))
		var mkey := "%d_%d" % [mix, miz]
		if not mega_chunks.has(mkey):
			mega_chunks[mkey] = {}
			mega_origins[mkey] = [Vector3.ZERO, 0]
		var sp_map: Dictionary = mega_chunks[mkey]
		if not sp_map.has(species):
			sp_map[species] = {
				"tfs": [],
				"cols": [],
				"dims": Vector2(
					float(vdef.get("impostor_width", 6.8)),
					float(vdef.get("impostor_height", 8.6))
				),
			}
		var sc_vec := xf.basis.get_scale()
		(sp_map[species]["tfs"] as Array).append(Transform3D(Basis.from_scale(sc_vec), pos))
		(sp_map[species]["cols"] as Array).append(item.get("color", Color.WHITE))
		var acc_m: Array = mega_origins[mkey]
		acc_m[0] = (acc_m[0] as Vector3) + pos
		acc_m[1] = int(acc_m[1]) + 1

		if col_body != null:
			var sc := float(item.get("scale", 1.0))
			var t_rad := float(vdef.get("trunk_radius", 0.35)) * sc
			var t_h := float(vdef.get("trunk_height", 3.2)) * sc
			if t_rad > 0.05 and t_h > 0.4:
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = t_rad
				cyl.height = t_h
				cs.shape = cyl
				cs.position = Vector3(pos.x, pos.y + t_h * 0.5 - 0.15, pos.z)
				col_body.add_child(cs)

	var batches := 0
	var shadow_batches := 0
	var impostor_batches := 0
	var total_trees := 0

	# Emit Near 32x32m Chunks (LOD0 + LOD1 + 6-Tri Cross+Cap Shadow Proxies)
	for ckey in near_chunks.keys():
		var acc: Array = near_origins[ckey]
		var chunk_center: Vector3 = (acc[0] as Vector3) / float(maxi(1, int(acc[1])))
		var chunk_node := Node3D.new()
		chunk_node.name = "TreeNearChunk_%s" % ckey
		chunk_node.position = chunk_center
		_chunks_root.add_child(chunk_node)

		var vbuckets: Dictionary = near_chunks[ckey]
		var species_shadow_tfs: Dictionary = {}
		var species_dims: Dictionary = {}

		for vkey in vbuckets.keys():
			var items: Array = vbuckets[vkey]
			if items.is_empty():
				continue
			var vdef: Dictionary = variant_defs[vkey]
			var species := str(vdef.get("species", "oak"))
			var local_tfs: Array[Transform3D] = []

			for it_v in items:
				var it: Dictionary = it_v
				var w_xf: Transform3D = it["transform"]
				local_tfs.append(Transform3D(w_xf.basis, w_xf.origin - chunk_center))
				total_trees += 1

			var bark_mat: Material = vdef.get("bark_mat", null)
			var leaf_mat: Material = vdef.get("leaf_mat", null)
			var lod0_bark: Mesh = vdef.get("lod0_bark", null)
			var lod0_leaf: Mesh = vdef.get("lod0_leaf", null)
			var lod1_bark: Mesh = vdef.get("lod1_bark", null)
			var lod1_leaf: Mesh = vdef.get("lod1_leaf", null)

			# LOD0: Full branching & canopy — cast_shadow = OFF
			if lod0_end > 0.01:
				if lod0_bark != null:
					_add_mmi(chunk_node, "%s_LOD0_Bark" % vkey, lod0_bark, bark_mat, local_tfs, [],
						GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0.0, lod0_end, 0.0, lod_fade_margin)
					batches += 1
				if lod0_leaf != null:
					_add_mmi(chunk_node, "%s_LOD0_Leaf" % vkey, lod0_leaf, leaf_mat, local_tfs, [],
						GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0.0, lod0_end, 0.0, lod_fade_margin)
					batches += 1

			# LOD1: Simplified 3D trunk & crown — cast_shadow = OFF
			var l1_begin := maxf(0.0, lod0_end - lod_fade_margin * 0.5)
			var l1_end := lod1_end if enable_distant_impostors else impostor_end
			if lod1_bark != null:
				_add_mmi(chunk_node, "%s_LOD1_Bark" % vkey, lod1_bark, bark_mat, local_tfs, [],
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, l1_begin, l1_end, lod_fade_margin, lod_fade_margin)
				batches += 1
			if lod1_leaf != null:
				_add_mmi(chunk_node, "%s_LOD1_Leaf" % vkey, lod1_leaf, leaf_mat, local_tfs, [],
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, l1_begin, l1_end, lod_fade_margin, lod_fade_margin)
				batches += 1

			# Gather transforms for paired 6-triangle Cross-Card + Crown-Cap Shadow Proxies
			if not species_shadow_tfs.has(species):
				species_shadow_tfs[species] = []
				species_dims[species] = Vector2(
					float(vdef.get("impostor_width", 6.8)),
					float(vdef.get("impostor_height", 8.6))
				)
			for l_xf in local_tfs:
				(species_shadow_tfs[species] as Array).append(l_xf)

		if enable_shadow_impostors and cast_shadows_for_group:
			for sp in species_shadow_tfs.keys():
				var stfs: Array = species_shadow_tfs[sp]
				if stfs.is_empty():
					continue
				var dims: Vector2 = species_dims[sp]
				var proxy_mesh := FoliageMeshLib.get_cross_cap_shadow_proxy(dims.x, dims.y, -0.35)
				var sh_mat := _get_shadow_impostor_material(sp)
				_add_mmi(chunk_node, "ShadowProxy6Tri_%s" % sp, proxy_mesh, sh_mat, stfs, [],
					GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, 0.0, shadow_max_distance, 0.0, 10.0)
				shadow_batches += 1
				batches += 1

	# Emit Distant 128x128m/256x256m HLOD Mega-Chunks (Trimmed 8-Vert Hemispherical Impostors!)
	if enable_distant_impostors:
		var imp_begin := maxf(0.0, lod1_end - lod_fade_margin * 0.5)
		for mkey in mega_chunks.keys():
			var acc_m: Array = mega_origins[mkey]
			var mega_center: Vector3 = (acc_m[0] as Vector3) / float(maxi(1, int(acc_m[1])))
			var mega_node := Node3D.new()
			mega_node.name = "TreeHLODMegaChunk_%s" % mkey
			mega_node.position = mega_center
			_chunks_root.add_child(mega_node)

			var sp_map: Dictionary = mega_chunks[mkey]
			for sp in sp_map.keys():
				var entry: Dictionary = sp_map[sp]
				var world_tfs: Array = entry["tfs"]
				var cols: Array = entry["cols"]
				if world_tfs.is_empty():
					continue
				var local_tfs: Array[Transform3D] = []
				for w_xf_v in world_tfs:
					var w_xf: Transform3D = w_xf_v
					local_tfs.append(Transform3D(w_xf.basis, w_xf.origin - mega_center))

				var dims: Vector2 = entry["dims"]
				var hull_mesh := FoliageMeshLib.get_trimmed_impostor_hull(dims.x, dims.y, -0.35)
				var imp_mat := _get_distant_impostor_material(sp)
				_add_mmi(mega_node, "LOD2_HLODImpostor_%s" % sp, hull_mesh, imp_mat, local_tfs, cols,
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, imp_begin, impostor_end, lod_fade_margin, 16.0)
				impostor_batches += 1
				batches += 1

	_last_stats = {
		"trees": total_trees,
		"near_chunks": near_chunks.size(),
		"hlod_mega_chunks": mega_chunks.size() if enable_distant_impostors else 0,
		"chunks": near_chunks.size(),
		"batches": batches,
		"shadow_impostor_batches": shadow_batches,
		"distant_impostor_batches": impostor_batches,
		"shadow_triangles": total_trees * 6 if (enable_shadow_impostors and cast_shadows_for_group) else 0,
	}
	return _last_stats


func _add_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	mat: Material,
	transforms: Array,
	colors: Array,
	shadow_mode: GeometryInstance3D.ShadowCastingSetting,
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
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = shadow_mode
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_begin_margin = margin_begin
	mmi.visibility_range_end_margin = margin_end
	if shadow_mode != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		mmi.visibility_range_fade_mode = visibility_fade_mode
	parent.add_child(mmi)
	return mmi


func _get_shadow_impostor_material(species: String) -> ShaderMaterial:
	if _shadow_mat_cache.has(species):
		return _shadow_mat_cache[species] as ShaderMaterial
	var smat := ShaderMaterial.new()
	smat.shader = ShadowImpostorShader
	smat.set_shader_parameter("tex_silhouette", FoliageMeshLib.get_tree_impostor_texture(species, 128))
	smat.set_shader_parameter("tex_top_crown", FoliageMeshLib.get_tree_top_crown_texture(species, 128))
	smat.set_shader_parameter("alpha_scissor_threshold", 0.42)
	smat.set_shader_parameter("sway_amp", 0.20 if species == "willow" else 0.14)
	_shadow_mat_cache[species] = smat
	return smat


func _get_distant_impostor_material(species: String) -> ShaderMaterial:
	if _distant_mat_cache.has(species):
		return _distant_mat_cache[species] as ShaderMaterial
	var smat := ShaderMaterial.new()
	smat.shader = DistantImpostorShader
	smat.set_shader_parameter("tex_impostor", FoliageMeshLib.get_tree_impostor_texture(species, 128))
	smat.set_shader_parameter("tex_top_crown", FoliageMeshLib.get_tree_top_crown_texture(species, 128))
	smat.set_shader_parameter("alpha_scissor_threshold", 0.40)
	smat.set_shader_parameter("mip_alpha_boost", 0.44)
	smat.set_shader_parameter("octa_grid_size", Vector2(1.0, 1.0))
	_distant_mat_cache[species] = smat
	return smat


func _clear_chunks() -> void:
	if _chunks_root != null and is_instance_valid(_chunks_root):
		_chunks_root.queue_free()
		_chunks_root = null
	var existing := get_node_or_null("TreeChunks")
	if existing != null:
		existing.queue_free()
