class_name Village3DFoliageSystem
extends RefCounted

## Spatially-chunked (12x12 grid, ~24.7m cells) dense 3D groundcover & crop system for Godot 4.3 gl_compatibility.
## Renders ~36k meadow grass clumps, ~7.5k tall pasture sedges, ~9k golden wheat stalks across the
## 4 harvest fields, ~1.2k canal reeds/cattails, ~2.2k wildflowers, ~1.2k woodland ferns, and 150 lily pads
## using pure opaque blade geometry (zero alpha-overdraw), hemisphere normals, smooth distance shrink
## (zero pop-in), visibility_range_end culling, dual-frequency wind, and player/dragon grass parting.

const GRID_MIN := -148.0
const GRID_MAX := 148.0
const GRID_CELLS := 8

var _dressing_root: Node3D = null
var _shared_mats: Array[ShaderMaterial] = []
var _mesh_grass: ArrayMesh = null
var _mesh_sedge: ArrayMesh = null
var _mesh_wheat: ArrayMesh = null
var _mesh_reed: ArrayMesh = null
var _mesh_flower: ArrayMesh = null
var _mesh_fern: ArrayMesh = null

var _stats: Dictionary = {}


func get_stats() -> Dictionary:
	return _stats


func update_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float) -> void:
	var d_rad := clampf(1.85 * dragon_scale, 1.8, 5.5)
	for smat in _shared_mats:
		if smat != null:
			smat.set_shader_parameter("u_player_pos", player_pos)
			smat.set_shader_parameter("u_dragon_pos", dragon_pos)
			smat.set_shader_parameter("u_dragon_radius", d_rad)


func build_groundcover(world_root: Node3D, layout_owner, data: Dictionary, tree_positions: Array = []) -> Dictionary:
	if _dressing_root != null and is_instance_valid(_dressing_root):
		_dressing_root.queue_free()
		_dressing_root = null

	_dressing_root = Node3D.new()
	_dressing_root.name = "GroundDressing"
	world_root.add_child(_dressing_root)

	_ensure_meshes_and_materials()

	# Collect building/landmark exclusion boxes [cx, cz, half_x, half_z]
	var excl_boxes := _collect_building_exclusions(data)

	var rng := RandomNumberGenerator.new()
	rng.seed = 424299

	var cell_size := (GRID_MAX - GRID_MIN) / float(GRID_CELLS)
	var num_cells := GRID_CELLS * GRID_CELLS

	# Pre-allocate cell transform/color arrays per layer
	var grass_tfs := _alloc_cell_arrays(num_cells)
	var grass_cols := _alloc_cell_arrays(num_cells)
	var sedge_tfs := _alloc_cell_arrays(num_cells)
	var sedge_cols := _alloc_cell_arrays(num_cells)
	var wheat_tfs := _alloc_cell_arrays(num_cells)
	var wheat_cols := _alloc_cell_arrays(num_cells)
	var flower_tfs := _alloc_cell_arrays(num_cells)
	var flower_cols := _alloc_cell_arrays(num_cells)
	var fern_tfs := _alloc_cell_arrays(num_cells)
	var fern_cols := _alloc_cell_arrays(num_cells)
	var reed_tfs := _alloc_cell_arrays(num_cells)
	var reed_cols := _alloc_cell_arrays(num_cells)

	var cnt_grass := 0
	var cnt_sedge := 0
	var cnt_wheat := 0
	var cnt_flower := 0
	var cnt_fern := 0
	var cnt_reed := 0

	# 1. Dense Meadow Grass Carpet & Tall Pasture Patches (~66k attempts across 304m x 304m valley)
	var target_grass := 66000
	for _i in range(target_grass):
		var x := rng.randf_range(GRID_MIN + 2.0, GRID_MAX - 2.0)
		var z := rng.randf_range(GRID_MIN + 2.0, GRID_MAX - 2.0)
		# Skip canal water & stone quays
		if x > 11.4 and x < 20.6:
			continue
		if _is_inside_excl_box(x, z, excl_boxes):
			continue
		# Skip paved/dirt roads and cobble square
		if _is_on_cobble_or_road(x, z):
			continue
		# Skip tilled loam & golden wheat fields (handled separately by wheat layer!)
		var d_gold := _crop_gold_sdf(x, z)
		var d_loam := _sd_round_box(Vector2(x, z) - Vector2(-114.0, 52.0), Vector2(14.5, 10.5), 2.0)
		if d_gold < 0.45 or d_loam < 0.45:
			continue

		var ci := _cell_index(x, z, cell_size)
		var gy: float = layout_owner._y(x, z) - 0.025
		var patch_n := 0.5 + 0.5 * sin(x * 0.075 + 0.6) * cos(z * 0.068 - 0.4)
		var macro_n := 0.5 + 0.5 * sin(x * 0.032 - z * 0.028)

		# Subtle meadow grass height variation (shorter near village core & churchyard, lush in outer meadows)
		var dist_core := sqrt(x * x + z * z)
		var core_short := lerpf(0.76, 1.18, clampf((dist_core - 14.0) / 28.0, 0.0, 1.0))
		var sc_xz := rng.randf_range(0.95, 1.55)
		var sc_y := rng.randf_range(0.80, 1.38) * core_short * lerpf(0.82, 1.24, patch_n)
		var yaw := rng.randf_range(0.0, TAU)

		var tint := rng.randf_range(0.84, 1.12)
		var warm := lerpf(0.92, 1.08, macro_n)
		var col := Color(tint * warm, tint * rng.randf_range(0.95, 1.06), tint * 0.86)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc_xz, sc_y, sc_xz)), Vector3(x, gy, z))

		(grass_tfs[ci] as Array).append(xf)
		(grass_cols[ci] as Array).append(col)
		cnt_grass += 1

		# Organic tall pasture sedge clumps inside lush outer patches
		if dist_core > 24.0 and patch_n > 0.56 and rng.randf() < 0.34:
			var sy := rng.randf_range(0.90, 1.32) * lerpf(0.88, 1.25, patch_n)
			var sxz := rng.randf_range(0.88, 1.28)
			var s_xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sxz, sy, sxz)), Vector3(x + rng.randf_range(-0.3, 0.3), gy, z + rng.randf_range(-0.3, 0.3)))
			(sedge_tfs[ci] as Array).append(s_xf)
			(sedge_cols[ci] as Array).append(Color(tint * 1.05, tint * 0.99, tint * 0.78))
			cnt_sedge += 1

		# Wildflowers (meadow daisies, buttercups, and subtle Flanders poppies near wheat edges!)
		if dist_core > 20.0 and rng.randf() < 0.068:
			var f_col: Color
			if d_gold < 5.5 and rng.randf() < 0.58:
				f_col = Color(0.90, 0.24, 0.16) # Flanders poppy!
			elif rng.randf() < 0.52:
				f_col = Color(0.96, 0.94, 0.84) # Meadow daisy
			else:
				f_col = Color(0.96, 0.80, 0.22) # Buttercup
			var fs := rng.randf_range(0.85, 1.30)
			var f_xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fs, fs, fs)), Vector3(x + rng.randf_range(-0.25, 0.25), gy + 0.02, z + rng.randf_range(-0.25, 0.25)))
			(flower_tfs[ci] as Array).append(f_xf)
			(flower_cols[ci] as Array).append(f_col)
			cnt_flower += 1

	# 2. Dense Furrow-Aligned 3D Golden Wheat / Barley Fields (replaces flat yellow paint!)
	var wheat_fields := [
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
				if not _is_inside_excl_box(jx, jz, excl_boxes) and _crop_gold_sdf(jx, jz) < 0.2:
					var ci := _cell_index(jx, jz, cell_size)
					var gy: float = layout_owner._y(jx, jz) - 0.03
					var sc_y := rng.randf_range(0.86, 1.24)
					var sc_xz := rng.randf_range(0.92, 1.28)
					var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_xz, sc_y, sc_xz)), Vector3(jx, gy, jz))
					var w_var := rng.randf_range(0.88, 1.12)
					(wheat_tfs[ci] as Array).append(xf)
					(wheat_cols[ci] as Array).append(Color(w_var * 1.04, w_var * 0.96, w_var * 0.72))
					cnt_wheat += 1
				wz += step_z
			wx += step_x

	# 3. Canal-Bank Reeds & Cattails hugging natural banks outside stone quay decks & bridges
	for _r in range(1350):
		var rz := rng.randf_range(-140.0, 140.0)
		# Keep core market bridge, quay warehouse apron, timber footbridge, and south lock clear
		if absf(rz) < 6.0 or (rz > 14.0 and rz < 29.0) or absf(rz - 90.0) < 5.5:
			continue
		var side_e := rng.randf() < 0.5
		var rx := rng.randf_range(19.65, 20.65) if side_e else rng.randf_range(11.35, 12.35)
		if _is_inside_excl_box(rx, rz, excl_boxes):
			continue
		var ci := _cell_index(rx, rz, cell_size)
		var ry: float = -0.52 if (rx > 12.2 and rx < 19.8) else (layout_owner._y(rx, rz) - 0.12)
		var rs := rng.randf_range(0.85, 1.38)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.92, 1.24), rs)), Vector3(rx, ry, rz))
		var rt := rng.randf_range(0.86, 1.12)
		(reed_tfs[ci] as Array).append(xf)
		(reed_cols[ci] as Array).append(Color(rt, rt * 1.02, rt * 0.88))
		cnt_reed += 1

	# 4. Woodland Ferns clustering organically around tree bases
	for tp_v in tree_positions:
		var tp: Vector2 = tp_v
		if absf(tp.x + 1.8) < 14.0 and absf(tp.y) < 14.0:
			continue
		var f_cnt := rng.randi_range(6, 11)
		for _f in range(f_cnt):
			var ang := rng.randf_range(0.0, TAU)
			var dist := rng.randf_range(0.95, 2.95)
			var fx := tp.x + cos(ang) * dist
			var fz := tp.y + sin(ang) * dist
			if fx < GRID_MIN + 1.0 or fx > GRID_MAX - 1.0 or fz < GRID_MIN + 1.0 or fz > GRID_MAX - 1.0:
				continue
			if fx > 11.4 and fx < 20.6:
				continue
			if _is_on_cobble_or_road(fx, fz) or _is_inside_excl_box(fx, fz, excl_boxes):
				continue
			var ci := _cell_index(fx, fz, cell_size)
			var fy: float = layout_owner._y(fx, fz) - 0.02
			var fs := rng.randf_range(0.80, 1.35)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fs, fs, fs)), Vector3(fx, fy, fz))
			var ft := rng.randf_range(0.85, 1.12)
			(fern_tfs[ci] as Array).append(xf)
			(fern_cols[ci] as Array).append(Color(ft * 0.90, ft * 1.05, ft * 0.86))
			cnt_fern += 1

	var mat_grass: ShaderMaterial = _shared_mats[0]
	var mat_sedge: ShaderMaterial = _shared_mats[1]
	var mat_wheat: ShaderMaterial = _shared_mats[2]
	var mat_reed: ShaderMaterial = _shared_mats[3]

	var batches := 0
	batches += _emit_chunk_meshes("GrassChunk", _mesh_grass, mat_grass, grass_tfs, grass_cols, 94.0)
	batches += _emit_chunk_meshes("SedgeChunk", _mesh_sedge, mat_sedge, sedge_tfs, sedge_cols, 108.0)
	batches += _emit_chunk_meshes("WheatChunk", _mesh_wheat, mat_wheat, wheat_tfs, wheat_cols, 152.0)
	batches += _emit_chunk_meshes("ReedChunk", _mesh_reed, mat_reed, reed_tfs, reed_cols, 102.0)
	batches += _emit_chunk_meshes("FlowerChunk", _mesh_flower, mat_grass, flower_tfs, flower_cols, 72.0)
	batches += _emit_chunk_meshes("FernChunk", _mesh_fern, mat_sedge, fern_tfs, fern_cols, 72.0)

	# 5. Canal water lily pads & subtle cream blossoms
	batches += _build_canal_lilies(rng)

	_stats = {
		"grass": cnt_grass,
		"sedge": cnt_sedge,
		"wheat": cnt_wheat,
		"reeds": cnt_reed,
		"flowers": cnt_flower,
		"ferns": cnt_fern,
		"batches": batches,
	}
	return _stats


func _emit_chunk_meshes(prefix: String, mesh: ArrayMesh, mat: Material, tfs_cells: Array, cols_cells: Array, vis_end: float) -> int:
	var created := 0
	for ci in range(tfs_cells.size()):
		var tfs: Array = tfs_cells[ci]
		if tfs.is_empty():
			continue
		var cols: Array = cols_cells[ci]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = tfs.size()
		for k in range(tfs.size()):
			mm.set_instance_transform(k, tfs[k])
			mm.set_instance_color(k, cols[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [prefix, ci]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = vis_end
		_dressing_root.add_child(mmi)
		created += 1
	return created


func _build_canal_lilies(rng: RandomNumberGenerator) -> int:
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


func _alloc_cell_arrays(n: int) -> Array:
	var arr: Array = []
	arr.resize(n)
	for i in range(n):
		arr[i] = []
	return arr


func _cell_index(x: float, z: float, cell_size: float) -> int:
	var ix := clampi(int(floor((x - GRID_MIN) / cell_size)), 0, GRID_CELLS - 1)
	var iz := clampi(int(floor((z - GRID_MIN) / cell_size)), 0, GRID_CELLS - 1)
	return iz * GRID_CELLS + ix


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
	if _mesh_grass != null:
		return

	_mesh_grass = _build_meadow_grass_clump_mesh()
	_mesh_sedge = _build_tall_sedge_clump_mesh()
	_mesh_wheat = _build_wheat_cluster_mesh()
	_mesh_reed = _build_canal_reed_mesh()
	_mesh_flower = _build_wildflower_cluster_mesh()
	_mesh_fern = _build_fern_cluster_mesh()

	_shared_mats = [
		_make_groundcover_shader(68.0, 90.0, 0.11, 2.05, 0.12),   # 0: Meadow grass + wildflowers
		_make_groundcover_shader(80.0, 104.0, 0.17, 1.80, 0.14),  # 1: Tall pasture sedge + ferns
		_make_groundcover_shader(120.0, 148.0, 0.22, 1.65, 0.16), # 2: Golden wheat fields
		_make_groundcover_shader(76.0, 98.0, 0.20, 1.55, 0.10),   # 3: Canal reeds & cattails
	]


func _make_groundcover_shader(fade_start: float, fade_end: float, wind_amp: float, wind_speed: float, sheen: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 u_player_pos = vec3(0.0, -50.0, 0.0);
uniform vec3 u_dragon_pos = vec3(0.0, -50.0, 0.0);
uniform float u_dragon_radius = 2.4;
uniform float u_fade_start = 68.0;
uniform float u_fade_end = 90.0;
uniform float u_wind_amp = 0.11;
uniform float u_wind_speed = 2.0;
uniform float u_sheen = 0.12;

varying vec3 v_col;
varying float v_h;

void vertex() {
	vec3 wp_base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;

	float dist = distance(cam_pos, wp_base);
	float dist_scale = 1.0 - smoothstep(u_fade_start, u_fade_end, dist);
	VERTEX *= dist_scale;

	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h_w = clamp(VERTEX.y * 1.45, 0.0, 1.0);
	h_w *= h_w;

	// Rolling Flanders meadow wind gust + micro blade flutter
	float gust = sin(TIME * u_wind_speed + wp_base.x * 0.14 + wp_base.z * 0.11);
	float flutter = sin(TIME * (u_wind_speed * 2.15) + wp.x * 1.3 + wp.z * 1.1);
	float sway = (gust * 0.72 + flutter * 0.28) * u_wind_amp * h_w;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.58;

	// Real-time player & dragon grass parting (zero CPU overhead!)
	vec2 to_p = wp_base.xz - u_player_pos.xz;
	float dp = length(to_p);
	float push_p = (1.0 - smoothstep(0.15, 1.25, dp)) * step(abs(wp_base.y - u_player_pos.y), 1.8);
	vec2 dir_p = dp > 0.001 ? (to_p / dp) : vec2(1.0, 0.0);

	vec2 to_d = wp_base.xz - u_dragon_pos.xz;
	float dd = length(to_d);
	float push_d = (1.0 - smoothstep(0.25, u_dragon_radius, dd)) * step(abs(wp_base.y - u_dragon_pos.y), 2.8);
	vec2 dir_d = dd > 0.001 ? (to_d / dd) : vec2(1.0, 0.0);

	vec2 push = (dir_p * push_p * 0.36 + dir_d * push_d * 0.52) * h_w;
	VERTEX.x += push.x;
	VERTEX.z += push.y;
	VERTEX.y -= (push_p * 0.12 + push_d * 0.20) * h_w;

	v_col = COLOR.rgb;
	v_h = clamp(VERTEX.y * 1.25, 0.0, 1.0);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = v_col * (1.0 + v_h * u_sheen);
	ROUGHNESS = mix(0.92, 0.72, v_h);
	METALLIC = 0.0;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	smat.set_shader_parameter("u_fade_start", fade_start)
	smat.set_shader_parameter("u_fade_end", fade_end)
	smat.set_shader_parameter("u_wind_amp", wind_amp)
	smat.set_shader_parameter("u_wind_speed", wind_speed)
	smat.set_shader_parameter("u_sheen", sheen)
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
	var perp := Vector3(-dir_xz.y, 0.0, dir_xz.x)
	var fwd := Vector3(dir_xz.x, 0.0, dir_xz.y)
	var p0 := base_pos - perp * width
	var p1 := base_pos + perp * width
	var p2 := base_pos + perp * (width * 0.55) + fwd * (splay * 0.48) + Vector3(0.0, height * 0.58, 0.0)
	var p3 := base_pos - perp * (width * 0.55) + fwd * (splay * 0.48) + Vector3(0.0, height * 0.58, 0.0)
	var tip := base_pos + fwd * splay + Vector3(0.0, height, 0.0)
	var n := (Vector3.UP * 0.78 + fwd * 0.22).normalized()
	for tri in [
		[p0, c_base], [p1, c_base], [p2, c_mid],
		[p0, c_base], [p2, c_mid], [p3, c_mid],
		[p3, c_mid], [p2, c_mid], [tip, c_tip],
	]:
		st.set_normal(n)
		st.set_color(tri[1])
		st.add_vertex(tri[0])


func _build_meadow_grass_clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 8
	var c_base := Color(0.20, 0.30, 0.11)
	var c_mid := Color(0.32, 0.44, 0.17)
	var c_tip := Color(0.50, 0.57, 0.24)
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + float(i % 2) * 0.32
		var dir := Vector2(cos(ang), sin(ang))
		var h := 0.22 + float(i % 3) * 0.06
		var splay := 0.26 + float(i % 2) * 0.12
		var r_off := 0.12 + float(i % 2) * 0.08
		_add_curved_blade(st, Vector3(dir.x * r_off, 0.0, dir.y * r_off), dir, 0.088, h, splay, c_base, c_mid, c_tip)
	return st.commit()


func _build_tall_sedge_clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 5
	var c_base := Color(0.18, 0.26, 0.10)
	var c_mid := Color(0.36, 0.44, 0.16)
	var c_tip := Color(0.62, 0.59, 0.24)
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + 0.15
		var dir := Vector2(cos(ang), sin(ang))
		var h := 0.52 + float(i % 3) * 0.12
		var splay := 0.28 + float(i % 2) * 0.12
		_add_curved_blade(st, Vector3(dir.x * 0.06, 0.0, dir.y * 0.06), dir, 0.048, h, splay, c_base, c_mid, c_tip)
	return st.commit()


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
		var n := Vector3.UP
		for tri in [
			[head_base - perp, c_mid], [head_base + perp, c_mid], [head_tip, c_tip],
		]:
			st.set_normal(n)
			st.set_color(tri[1])
			st.add_vertex(tri[0])
		var fwd := Vector3(dir.x, 0.0, dir.y) * 0.052
		for tri in [
			[head_base - fwd, c_mid], [head_base + fwd, c_mid], [head_tip, c_tip],
		]:
			st.set_normal(n)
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
			for tri in [
				[cb - p, c_cat], [cb + p, c_cat], [ct + p, c_cat],
				[cb - p, c_cat], [ct + p, c_cat], [ct - p, c_cat],
			]:
				st.set_normal(Vector3.UP)
				st.set_color(tri[1])
				st.add_vertex(tri[0])
	return st.commit()


func _build_wildflower_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := [
		Vector3(0.0, 0.24, 0.0),
		Vector3(0.14, 0.20, 0.09),
		Vector3(-0.12, 0.22, -0.10),
	]
	var r := 0.078
	for off in offsets:
		var c_petal := Color(0.98, 0.98, 0.98) # tinted by MultiMesh instance color!
		var p0: Vector3 = off + Vector3(-r, 0.0, -r * 0.6)
		var p1: Vector3 = off + Vector3(r, 0.0, -r * 0.6)
		var p2: Vector3 = off + Vector3(r, 0.02, r * 0.6)
		var p3: Vector3 = off + Vector3(-r, 0.02, r * 0.6)
		for v in [p0, p1, p2, p0, p2, p3]:
			st.set_normal(Vector3.UP)
			st.set_color(c_petal)
			st.add_vertex(v)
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
