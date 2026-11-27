extends RefCounted

## Procedural 3D diorama builder for Frontier Wilds (`wilds`, 2880x2160).
## Converts the organic Whispering Pines woodland, carved Gorge & Creek rivers with
## cascading waterfalls, elevated Granite Escarpment plateau & cliff drop, stone &
## timber bridges, campfires, watchtower outpost, Obsidian Hollow, and 20 forest
## clearings into a multi-level Octopath-style HD-2D diorama.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1440.0, 1080.0)
const HIGH_Y := 1.65
const LOW_WATER_Y := -0.68
const RIVER_CARVE_DEPTH := 1.18
const GRID_STEP := 24.0

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_HARBOR_COBBLE := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"

const STONE_BRIDGE_RECT := Rect2(468, 254, 128, 114)
const TIMBER_BRIDGE_RECT := Rect2(480, 1286, 128, 114)

static var _waterfall_shader: Shader = null


static func _smooth01(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 1.0 if x >= edge1 else 0.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _ridge_x_at_y(y: float) -> float:
	# Matches FrontierWildsMapData.ridge_pts eastern spine:
	# (1015, 480) -> (1018, 860) -> (1022, 1290) -> (1008, 1740) -> (1012, 2240)
	if y <= 480.0:
		return 1015.0
	if y <= 860.0:
		return lerpf(1015.0, 1018.0, (y - 480.0) / 380.0)
	if y <= 1290.0:
		return lerpf(1018.0, 1022.0, (y - 860.0) / 430.0)
	if y <= 1740.0:
		return lerpf(1022.0, 1008.0, (y - 1290.0) / 450.0)
	if y <= 2240.0:
		return lerpf(1008.0, 1012.0, (y - 1740.0) / 500.0)
	return 1012.0


static func _ridge_y_at_x(x: float) -> float:
	# Matches FrontierWildsMapData.ridge_pts northern lip:
	# (500, 495) -> (770, 500) -> (1015, 480)
	if x <= 500.0:
		return 495.0
	if x <= 770.0:
		return lerpf(495.0, 500.0, (x - 500.0) / 270.0)
	if x <= 1015.0:
		return lerpf(500.0, 480.0, (x - 770.0) / 245.0)
	return 480.0


static func plateau_y_at(p2d: Vector2) -> float:
	var rx := _ridge_x_at_y(p2d.y)
	var ry := _ridge_y_at_x(p2d.x)
	var t_east := _smooth01(rx - 26.0, rx + 6.0, p2d.x)
	var t_north := _smooth01(ry + 26.0, ry - 6.0, p2d.y)
	var t_cliff := maxf(t_east, t_north)
	# Walkable western hillside ramp from West Gorge Bank (y >= 705) up to Obsidian Hollow (y <= 445)
	var t_west_ramp := _smooth01(705.0, 445.0, p2d.y)
	var t_x_blend := _smooth01(410.0, 452.0, p2d.x)
	return lerpf(t_west_ramp, t_cliff, t_x_blend) * HIGH_Y


static func ground_y_at(p2d: Vector2) -> float:
	var base_y := plateau_y_at(p2d)
	if STONE_BRIDGE_RECT.has_point(p2d) or TIMBER_BRIDGE_RECT.has_point(p2d):
		return base_y + 0.08
	return base_y


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func _gorge_water_y_at(p2d: Vector2) -> float:
	var t_drop := _smooth01(476.0, 522.0, p2d.y)
	return lerpf(HIGH_Y - 0.62, LOW_WATER_Y, t_drop)


static func _creek_water_y_at(p2d: Vector2) -> float:
	var t_drop := _smooth01(414.0, 460.0, p2d.y)
	return lerpf(HIGH_Y - 0.42, HIGH_Y - 0.72, t_drop)


static func _build_segment_cache(pts: PackedVector2Array, pad: float) -> Dictionary:
	var segs: Array[Dictionary] = []
	var bounds := Rect2()
	var has_b := false
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var r := Rect2(
			Vector2(minf(a.x, b.x) - pad, minf(a.y, b.y) - pad),
			Vector2(absf(a.x - b.x) + pad * 2.0, absf(a.y - b.y) + pad * 2.0)
		)
		segs.append({"a": a, "b": b, "rect": r})
		bounds = r if not has_b else bounds.merge(r)
		has_b = true
	return {"bounds": bounds, "segs": segs}


static func _dist_to_seg_cache(p: Vector2, cache: Dictionary) -> float:
	var bounds: Rect2 = cache["bounds"]
	if not bounds.has_point(p):
		return 1e6
	var best := 1e6
	for seg: Dictionary in cache["segs"]:
		var r: Rect2 = seg["rect"]
		if not r.has_point(p):
			continue
		var cp := Geometry2D.get_closest_point_to_segment(p, seg["a"], seg["b"])
		var d := p.distance_to(cp)
		if d < best:
			best = d
	return best


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = bool(root.get_meta("open_world_chunk", false))
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.06, 0.10, 0.20),
			Color(0.18, 0.24, 0.34),
			Color(0.14, 0.18, 0.26),
			0.72,
			Color(0.84, 0.88, 0.98),
			0.0028
		)

	_build_base_terrain_and_horizon(root, region_ref, handles, is_ow)
	_build_rivers_and_bridges(root, region_ref)
	_build_clearings_and_trails(root, region_ref)
	_build_escarpment_ridge(root, region_ref, assets_ref)
	_build_outpost_and_landmarks(root, region_ref, assets_ref, handles)
	_build_woodland_props_and_fires(root, region_ref, assets_ref, handles)
	return handles


static func _add_ground_slab(
	parent: Node3D,
	rect: Rect2,
	y_top: float,
	thickness: float,
	tex_path: String,
	uv_dens: float = 0.55,
	tint: Color = Color.WHITE
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material(region_ref) -> ShaderMaterial:
	var splat_rect := Rect2(-160.0, -160.0, 3200.0, 2480.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 320, 240)
	var gorge_pts := PackedVector2Array([Vector2(545.0, -240.0)])
	var creek_pts := PackedVector2Array([Vector2(1870.0, -240.0)])
	if region_ref != null:
		gorge_pts.append_array(region_ref.gorge_river_pts)
		gorge_pts.append(Vector2(510.0, 2400.0))
		creek_pts.append_array(region_ref.creek_river_pts)
		creek_pts.append(Vector2(3200.0, 530.0))

	# Ch 1 (G): Moss mottle + mossy riverbank fringes + moss clearings
	sc.paint_mottle(1, 0.68, 0.0045, 0.45, 307)
	sc.paint_polyline(gorge_pts, 82.0, 1, 0.78, 62.0)
	sc.paint_polyline(creek_pts, 76.0, 1, 0.78, 58.0)

	# Ch 0 (R): Subtle woodland earth mottle + curved woodland trails + needle/ash clearings
	sc.paint_mottle(0, 0.34, 0.0052, 0.60, 313)
	if region_ref != null:
		for tr: Dictionary in region_ref.trail_polylines:
			var pts: PackedVector2Array = tr.get("pts", PackedVector2Array())
			var hw: float = float(tr.get("hw", 56.0))
			sc.paint_polyline(pts, hw * 0.90, 0, 1.0, 66.0)
		for cl: Dictionary in region_ref.clearings:
			var cpos: Vector2 = cl.get("pos", Vector2.ZERO)
			var rad: float = float(cl.get("r", 120.0))
			var surf: String = str(cl.get("surface", "needle"))
			match surf:
				"needle":
					sc.paint_circle(cpos, rad * 0.88, 0, 1.0, 74.0)
				"ash":
					sc.paint_circle(cpos, rad * 0.86, 0, 0.92, 74.0)
				"moss":
					sc.paint_circle(cpos, rad * 0.92, 1, 0.95, 78.0)
				"hollow":
					sc.paint_circle(cpos, minf(rad * 0.78, 90.0), 2, 0.96, 74.0)
				"frost":
					sc.paint_circle(cpos, rad * 0.98, 3, 1.0, 92.0)

		# Campfire ash/peat scorch rings
		for fpos: Vector2 in [region_ref.FIRE_0_POS, region_ref.FIRE_ALPHA_POS, region_ref.FIRE_BETA_POS]:
			sc.paint_circle(fpos, 46.0, 2, 0.84, 48.0)

	# Keep dirt & moss cleanly outside the deep wet peat riverbed
	sc.erase_polyline(gorge_pts, 44.0, 0, 28.0)
	sc.erase_polyline(creek_pts, 40.0, 0, 28.0)
	sc.erase_polyline(gorge_pts, 40.0, 1, 28.0)
	sc.erase_polyline(creek_pts, 36.0, 1, 28.0)

	# Ch 2 (B): Wet peat riverbeds & sloping banks
	sc.paint_polyline(gorge_pts, 54.0, 2, 1.0, 52.0)
	sc.paint_polyline(creek_pts, 50.0, 2, 1.0, 48.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_PINE_NEEDLES,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_MOSS,
		"tex_b": TEX_PEAT,
		"tex_a": TEX_STONE,
		"tint_base": Color(0.88, 0.92, 0.86),
		"tint_r": Color(0.92, 0.86, 0.78),
		"tint_g": Color(0.78, 0.92, 0.74),
		"tint_b": Color(0.54, 0.50, 0.48),
		"tint_a": Color(0.84, 0.94, 1.06),
		"uv_base": 0.42,
		"uv_r": 0.55,
		"uv_g": 0.46,
		"uv_b": 0.48,
		"uv_a": 0.56,
		"side_layer": 3,
		"wet_layer": 3,
		"wobble_world_m": 1.55,
		"edge_noise_amp": 0.40,
		"blend_sharpness": 0.56,
		"fusion_softness": 0.68,
		"seam_tint_amp": 0.16,
		"dist_anti_moire": 0.72,
		"macro_var_amp": 0.16,
	})


static func _build_base_terrain_and_horizon(root: Node3D, region_ref, handles: Dictionary, is_ow: bool = false) -> void:
	var gorge_pts: PackedVector2Array = region_ref.gorge_river_pts if region_ref != null else PackedVector2Array()
	var creek_pts: PackedVector2Array = region_ref.creek_river_pts if region_ref != null else PackedVector2Array()
	var gorge_cache := _build_segment_cache(gorge_pts, 64.0)
	var creek_cache := _build_segment_cache(creek_pts, 58.0)
	var splat_mat := _build_splat_material(region_ref)

	# Sculpted 3D heightfield (clamped strictly to [0..2880, 0..2160] in open-world)
	var x0 := 0.0 if is_ow else -120.0
	var z0 := 0.0 if is_ow else -120.0
	var cols := 120 if is_ow else 130
	var rows := 90 if is_ow else 100
	var vstride := cols + 1

	var heights := PackedFloat32Array()
	heights.resize((cols + 1) * (rows + 1))
	var carves := PackedFloat32Array()
	carves.resize((cols + 1) * (rows + 1))

	for iz in range(rows + 1):
		var py := z0 + float(iz) * GRID_STEP
		for ix in range(cols + 1):
			var px := x0 + float(ix) * GRID_STEP
			var p := Vector2(px, py)
			var base_y := plateau_y_at(p)
			var d_g := _dist_to_seg_cache(p, gorge_cache)
			var d_c := _dist_to_seg_cache(p, creek_cache)
			var g_carve := 1.0 - _smooth01(26.0, 58.0, d_g)
			var c_carve := 1.0 - _smooth01(22.0, 52.0, d_c)
			var c_depth := lerpf(0.88, RIVER_CARVE_DEPTH, _smooth01(414.0, 460.0, py))
			var carve_amount := maxf(g_carve * RIVER_CARVE_DEPTH, c_carve * c_depth)
			var idx := iz * vstride + ix
			heights[idx] = base_y - carve_amount
			carves[idx] = maxf(g_carve, c_carve)

	var smooth_norms := PackedVector3Array()
	smooth_norms.resize((cols + 1) * (rows + 1))
	var step_m := GRID_STEP / PX_PER_M
	for iz in range(rows + 1):
		var iz0 := maxi(0, iz - 1)
		var iz1 := mini(rows, iz + 1)
		var dz_span := float(iz1 - iz0) * step_m
		for ix in range(cols + 1):
			var ix0 := maxi(0, ix - 1)
			var ix1 := mini(cols, ix + 1)
			var dx_span := float(ix1 - ix0) * step_m
			var dhdx := (heights[iz * vstride + ix1] - heights[iz * vstride + ix0]) / maxf(0.01, dx_span)
			var dhdz := (heights[iz1 * vstride + ix] - heights[iz0 * vstride + ix]) / maxf(0.01, dz_span)
			smooth_norms[iz * vstride + ix] = Vector3(-dhdx, 1.0, -dhdz).normalized()

	var floor_st := SurfaceTool.new()
	floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cliff_st := SurfaceTool.new()
	cliff_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var floor_tris := 0
	var cliff_tris := 0

	for iz in range(rows):
		var py0 := z0 + float(iz) * GRID_STEP
		var py1 := py0 + GRID_STEP
		for ix in range(cols):
			var px0 := x0 + float(ix) * GRID_STEP
			var px1 := px0 + GRID_STEP

			var i00 := iz * vstride + ix
			var i10 := i00 + 1
			var i01 := i00 + vstride
			var i11 := i01 + 1

			var h00 := heights[i00]
			var h10 := heights[i10]
			var h01 := heights[i01]
			var h11 := heights[i11]

			var v00 := to_3d(Vector2(px0, py0), h00)
			var v10 := to_3d(Vector2(px1, py0), h10)
			var v01 := to_3d(Vector2(px0, py1), h01)
			var v11 := to_3d(Vector2(px1, py1), h11)

			var c_max := maxf(maxf(carves[i00], carves[i10]), maxf(carves[i01], carves[i11]))
			var h_min := minf(minf(h00, h10), minf(h01, h11))
			var h_max := maxf(maxf(h00, h10), maxf(h01, h11))
			var cx := (px0 + px1) * 0.5

			if c_max <= 0.08 and (h_max - h_min) > 0.32 and cx >= 448.0:
				_emit_cliff_quad(cliff_st, v00, v10, v01, v11, 0.58)
				cliff_tris += 2
			else:
				var u00 := Vector2(v00.x, v00.z) * 0.42
				var u10 := Vector2(v10.x, v10.z) * 0.42
				var u01 := Vector2(v01.x, v01.z) * 0.42
				var u11 := Vector2(v11.x, v11.z) * 0.42
				_emit_quad_smooth(floor_st, v00, v10, v01, v11, smooth_norms[i00], smooth_norms[i10], smooth_norms[i01], smooth_norms[i11], u00, u10, u01, u11)
				floor_tris += 2

	var terrain_meshes: Array[MeshInstance3D] = []
	if floor_tris > 0:
		floor_st.index()
		var floor_mi := MeshInstance3D.new()
		floor_mi.name = "WildsTerrainSurface"
		floor_mi.mesh = floor_st.commit()
		floor_mi.material_override = splat_mat
		floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(floor_mi)
		terrain_meshes.append(floor_mi)

	if cliff_tris > 0:
		cliff_st.index()
		var cliff_mi := MeshInstance3D.new()
		cliff_mi.name = "WildsGraniteEscarpment"
		cliff_mi.mesh = cliff_st.commit()
		cliff_mi.material_override = HD2DLib.make_surface_material(TEX_STONE, 1.0, 0.92, Color(0.80, 0.82, 0.86), false)
		cliff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(cliff_mi)
		terrain_meshes.append(cliff_mi)

	handles["terrain_meshes"] = terrain_meshes

	# Outer surround slabs outside [-120..3000, -120..2280] extending to ±1600px (sharing splat_mat on woodland)
	# North surround (at HIGH_Y, split cleanly around Gorge entry x=500..590 & Creek entry x=1820..1920)
	if not is_ow:
		_add_ground_slab(root, Rect2(-1600.0, -1600.0, 2100.0, 1480.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		_add_ground_slab(root, Rect2(500.0, -1600.0, 90.0, 1480.0), HIGH_Y - RIVER_CARVE_DEPTH, 1.1, TEX_PEAT, 0.48, Color(0.56, 0.52, 0.48))
		_add_ground_slab(root, Rect2(590.0, -1600.0, 1230.0, 1480.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		_add_ground_slab(root, Rect2(1820.0, -1600.0, 100.0, 1480.0), HIGH_Y - 0.88, 1.1, TEX_PEAT, 0.48, Color(0.56, 0.52, 0.48))
		_add_ground_slab(root, Rect2(1920.0, -1600.0, 2560.0, 1480.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat

		# West surround (HIGH_Y north of y=445, gentle ramp y=445..705, 0.0 south of y=705)
		_add_ground_slab(root, Rect2(-1600.0, -120.0, 1480.0, 565.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		_add_ground_slab(root, Rect2(-1600.0, 705.0, 1480.0, 1575.0), 0.0, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		var west_ramp := _build_ramp_slab(Rect2(-1600.0, 445.0, 1480.0, 260.0), HIGH_Y, 0.0, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86))
		west_ramp.material_override = splat_mat
		root.add_child(west_ramp)
		terrain_meshes.append(west_ramp)

		# East surround (HIGH_Y, split cleanly around Creek exit y=480..580)
		_add_ground_slab(root, Rect2(3000.0, -120.0, 1480.0, 600.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		_add_ground_slab(root, Rect2(3000.0, 480.0, 1480.0, 100.0), HIGH_Y - RIVER_CARVE_DEPTH, 1.1, TEX_PEAT, 0.48, Color(0.56, 0.52, 0.48))
		_add_ground_slab(root, Rect2(3000.0, 580.0, 1480.0, 1700.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat

		# South surround (0.0 west of x=1000 split around Gorge exit x=465..555, stone cliff x=1000..1020, HIGH_Y east of x=1020)
		_add_ground_slab(root, Rect2(-1600.0, 2280.0, 2065.0, 1480.0), 0.0, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		_add_ground_slab(root, Rect2(465.0, 2280.0, 90.0, 1480.0), -RIVER_CARVE_DEPTH, 1.1, TEX_PEAT, 0.48, Color(0.56, 0.52, 0.48))
		_add_ground_slab(root, Rect2(555.0, 2280.0, 445.0, 1480.0), 0.0, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat
		_add_ground_slab(root, Rect2(1000.0, 2280.0, 24.0, 1480.0), HIGH_Y, 2.0, TEX_STONE, 0.58, Color(0.80, 0.82, 0.86))
		_add_ground_slab(root, Rect2(1020.0, 2280.0, 3460.0, 1480.0), HIGH_Y, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86)).material_override = splat_mat

		# 3D treeline horizon ridges placed at local perimeter height
		_build_elevated_horizon_treeline(root, 62.0, 58.0, Color(0.08, 0.12, 0.16))


static func _emit_quad_smooth(
	st: SurfaceTool,
	v00: Vector3, v10: Vector3, v01: Vector3, v11: Vector3,
	n00: Vector3, n10: Vector3, n01: Vector3, n11: Vector3,
	u00: Vector2, u10: Vector2, u01: Vector2, u11: Vector2
) -> void:
	st.set_normal(n00); st.set_uv(u00); st.add_vertex(v00)
	st.set_normal(n10); st.set_uv(u10); st.add_vertex(v10)
	st.set_normal(n11); st.set_uv(u11); st.add_vertex(v11)

	st.set_normal(n00); st.set_uv(u00); st.add_vertex(v00)
	st.set_normal(n11); st.set_uv(u11); st.add_vertex(v11)
	st.set_normal(n01); st.set_uv(u01); st.add_vertex(v01)


static func _cliff_uv(v: Vector3, n: Vector3, dens: float) -> Vector2:
	if absf(n.x) >= absf(n.z) and absf(n.x) >= absf(n.y):
		return Vector2(v.z, -v.y) * dens
	if absf(n.z) >= absf(n.y):
		return Vector2(v.x, -v.y) * dens
	return Vector2(v.x, v.z) * dens


static func _emit_cliff_quad(st: SurfaceTool, v00: Vector3, v10: Vector3, v01: Vector3, v11: Vector3, dens: float) -> void:
	var n1 := (v11 - v00).cross(v10 - v00).normalized()
	if n1.length_squared() < 0.001:
		n1 = Vector3.UP
	st.set_normal(n1); st.set_uv(_cliff_uv(v00, n1, dens)); st.add_vertex(v00)
	st.set_normal(n1); st.set_uv(_cliff_uv(v10, n1, dens)); st.add_vertex(v10)
	st.set_normal(n1); st.set_uv(_cliff_uv(v11, n1, dens)); st.add_vertex(v11)

	var n2 := (v01 - v00).cross(v11 - v00).normalized()
	if n2.length_squared() < 0.001:
		n2 = Vector3.UP
	st.set_normal(n2); st.set_uv(_cliff_uv(v00, n2, dens)); st.add_vertex(v00)
	st.set_normal(n2); st.set_uv(_cliff_uv(v11, n2, dens)); st.add_vertex(v11)
	st.set_normal(n2); st.set_uv(_cliff_uv(v01, n2, dens)); st.add_vertex(v01)


static func _build_ramp_slab(rect: Rect2, y_north: float, y_south: float, tex_path: String, uv_dens: float, tint: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v00 := to_3d(Vector2(rect.position.x, rect.position.y), y_north)
	var v10 := to_3d(Vector2(rect.end.x, rect.position.y), y_north)
	var v01 := to_3d(Vector2(rect.position.x, rect.end.y), y_south)
	var v11 := to_3d(Vector2(rect.end.x, rect.end.y), y_south)
	var nrm := (v01 - v00).cross(v10 - v00).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	_emit_quad_smooth(
		st, v00, v10, v01, v11, nrm, nrm, nrm, nrm,
		Vector2(v00.x, v00.z) * uv_dens, Vector2(v10.x, v10.z) * uv_dens,
		Vector2(v01.x, v01.z) * uv_dens, Vector2(v11.x, v11.z) * uv_dens
	)
	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = HD2DLib.make_surface_material(tex_path, 1.0, 0.90, tint, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_elevated_horizon_treeline(root: Node3D, rx: float, rz: float, col: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.94
	var hill_m := CylinderMesh.new()
	hill_m.top_radius = 0.25
	hill_m.bottom_radius = 2.6
	hill_m.height = 4.6
	hill_m.radial_segments = 7
	var step := 6.5
	var x := -rx
	while x <= rx:
		for z_s: float in [-rz, rz]:
			var m := MeshInstance3D.new()
			m.mesh = hill_m
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var h_sc := 0.85 + 0.45 * absf(sin(x * 0.37))
			var base_h := HIGH_Y if (z_s < 0.0 or x > -11.5) else 0.0
			m.scale = Vector3(1.15, h_sc, 1.15)
			m.position = Vector3(x, base_h + 2.0 * h_sc, z_s)
			root.add_child(m)
		x += step
	var z := -rz + step
	while z <= rz - step:
		for x_s: float in [-rx, rx]:
			var m2 := MeshInstance3D.new()
			m2.mesh = hill_m
			m2.material_override = mat
			m2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var h_sc2 := 0.85 + 0.45 * absf(cos(z * 0.41))
			var base_h2 := HIGH_Y if (x_s > 0.0 or z < -16.5) else 0.0
			m2.scale = Vector3(1.15, h_sc2, 1.15)
			m2.position = Vector3(x_s, base_h2 + 2.0 * h_sc2, z)
			root.add_child(m2)
		z += step


static func _subdivide_polyline(pts: PackedVector2Array, seg_max_px: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2:
		return pts
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var dist := a.distance_to(b)
		var steps := maxi(1, int(ceilf(dist / maxf(4.0, seg_max_px))))
		for s in range(steps):
			out.append(a.lerp(b, float(s) / float(steps)))
	out.append(pts[pts.size() - 1])
	return out


static func _build_variable_y_ribbon_mesh(
	raw_pts: PackedVector2Array,
	width_px: float,
	y_fn: Callable,
	uv_scale: float = 0.15,
	seg_max_px: float = 24.0
) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var pts := _subdivide_polyline(raw_pts, seg_max_px)
	if pts.size() < 2:
		return mesh

	var half_w: float = (width_px * 0.5) / PX_PER_M
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var center3s: Array[Vector3] = []
	center3s.resize(pts.size())
	for i in range(pts.size()):
		var p := pts[i]
		center3s[i] = to_3d(p, float(y_fn.call(p)))

	var accum_dist := 0.0
	for i in range(pts.size()):
		var p := pts[i]
		if i > 0:
			accum_dist += pts[i - 1].distance_to(p) / PX_PER_M
		var tangent := Vector2.ZERO
		if i > 0:
			tangent += (p - pts[i - 1]).normalized()
		if i < pts.size() - 1:
			tangent += (pts[i + 1] - p).normalized()
		tangent = Vector2.DOWN if tangent.length_squared() < 0.001 else tangent.normalized()
		var nrm2 := Vector2(-tangent.y, tangent.x)
		var c3 := center3s[i]
		var off3 := Vector3(nrm2.x * half_w, 0.0, nrm2.y * half_w)

		var prev3 := center3s[maxi(0, i - 1)]
		var next3 := center3s[mini(pts.size() - 1, i + 1)]
		var slope_dir := (next3 - prev3)
		var up_nrm := Vector3.UP
		if slope_dir.length_squared() > 0.0001:
			var side3 := Vector3(nrm2.x, 0.0, nrm2.y).normalized()
			up_nrm = side3.cross(slope_dir.normalized()).normalized()
			if up_nrm.y < 0.0:
				up_nrm = -up_nrm

		verts.append(c3 + off3)
		verts.append(c3)
		verts.append(c3 - off3)
		norms.append(up_nrm)
		norms.append(up_nrm)
		norms.append(up_nrm)
		var v_coord := accum_dist * uv_scale
		uvs.append(Vector2(0.0, v_coord))
		uvs.append(Vector2(0.5, v_coord))
		uvs.append(Vector2(1.0, v_coord))

		if i > 0:
			var b0 := (i - 1) * 3
			var b1 := i * 3
			indices.append(b0 + 0); indices.append(b0 + 1); indices.append(b1 + 1)
			indices.append(b0 + 0); indices.append(b1 + 1); indices.append(b1 + 0)
			indices.append(b0 + 1); indices.append(b0 + 2); indices.append(b1 + 2)
			indices.append(b0 + 1); indices.append(b1 + 2); indices.append(b1 + 1)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _get_waterfall_shader() -> Shader:
	if _waterfall_shader != null:
		return _waterfall_shader
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

uniform vec3 water_col : source_color = vec3(0.08, 0.24, 0.40);
uniform vec3 foam_col : source_color = vec3(0.66, 0.84, 0.94);
uniform float fall_speed = 2.6;

void fragment() {
	vec2 uv_q = floor(UV * vec2(20.0, 32.0)) / vec2(20.0, 32.0);
	float streak = sin(uv_q.x * 34.0) * 0.5 + 0.5;
	float flow = sin(uv_q.y * 22.0 - TIME * fall_speed * 3.2 + streak * 2.8) * 0.5 + 0.5;
	float side_fade = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	float end_fade = smoothstep(0.0, 0.18, UV.y) * smoothstep(1.0, 0.80, UV.y);
	float lip_foam = smoothstep(0.24, 0.0, UV.y) * 0.65 + smoothstep(0.68, 0.96, UV.y) * 0.72;
	float f = clamp(flow * 0.48 + streak * 0.22 + lip_foam, 0.0, 1.0);
	float band = floor(f * 5.0) / 5.0;
	ALBEDO = mix(water_col, foam_col, band);
	EMISSION = foam_col * (band * 0.10);
	ALPHA = clamp((0.68 + band * 0.28) * side_fade * end_fade, 0.0, 0.94);
	ROUGHNESS = 0.42;
}
"""
	_waterfall_shader = sh
	return _waterfall_shader


static func _add_waterfall_curtain(
	root: Node3D,
	top_pos: Vector2,
	bot_pos: Vector2,
	width_px: float,
	top_y: float,
	bot_y: float
) -> void:
	var pts := PackedVector2Array([
		top_pos,
		top_pos.lerp(bot_pos, 0.33),
		top_pos.lerp(bot_pos, 0.68),
		bot_pos,
	])
	var y_fn := func(p: Vector2) -> float:
		var t := clampf((p.y - top_pos.y) / maxf(1.0, bot_pos.y - top_pos.y), 0.0, 1.0)
		var curve := t * t * (3.0 - 2.0 * t)
		return lerpf(top_y, bot_y, curve) + 0.05
	var len_m := maxf(0.25, top_pos.distance_to(bot_pos) / PX_PER_M)
	var mesh := _build_variable_y_ribbon_mesh(pts, width_px, y_fn, 1.0 / len_m, 10.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_waterfall_shader()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func _build_rivers_and_bridges(root: Node3D, region_ref) -> void:
	if region_ref == null:
		return

	var water_mat := ShaderMaterial.new()
	water_mat.shader = load("res://assets/shaders/hd2d_fen_water.gdshader")
	water_mat.set_shader_parameter("deep_color", Color(0.05, 0.16, 0.28))
	water_mat.set_shader_parameter("crest_color", Color(0.16, 0.36, 0.52))
	water_mat.set_shader_parameter("foam_color", Color(0.62, 0.80, 0.90))
	water_mat.set_shader_parameter("wave_speed", 1.35)
	water_mat.set_shader_parameter("wave_height", 0.045)
	water_mat.set_shader_parameter("foam_threshold", 0.72)

	# Gorge River extended across north/south outer surrounds
	if region_ref.gorge_river_pts.size() >= 2:
		var gorge_ext := PackedVector2Array([Vector2(545.0, -1600.0)])
		gorge_ext.append_array(region_ref.gorge_river_pts)
		gorge_ext.append(Vector2(510.0, 3760.0))
		var gorge_mi := MeshInstance3D.new()
		gorge_mi.name = "GorgeRiverWater"
		gorge_mi.mesh = _build_variable_y_ribbon_mesh(gorge_ext, 88.0, func(p: Vector2) -> float: return _gorge_water_y_at(p), 0.14, 24.0)
		gorge_mi.material_override = water_mat
		gorge_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gorge_mi)

	# Misty Ravine Creek extended across north/east outer surrounds
	if region_ref.creek_river_pts.size() >= 2:
		var creek_ext := PackedVector2Array([Vector2(1870.0, -1600.0)])
		creek_ext.append_array(region_ref.creek_river_pts)
		creek_ext.append(Vector2(4480.0, 530.0))
		var creek_mi := MeshInstance3D.new()
		creek_mi.name = "MistyCreekWater"
		creek_mi.mesh = _build_variable_y_ribbon_mesh(creek_ext, 80.0, func(p: Vector2) -> float: return _creek_water_y_at(p), 0.14, 24.0)
		creek_mi.material_override = water_mat
		creek_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(creek_mi)

	# 3D animated waterfall foam curtains & plunge spray
	_add_waterfall_curtain(root, Vector2(496.0, 476.0), Vector2(494.0, 526.0), 74.0, HIGH_Y - 0.56, LOW_WATER_Y + 0.04)
	_add_waterfall_curtain(root, Vector2(1844.0, 412.0), Vector2(1862.0, 464.0), 66.0, HIGH_Y - 0.38, HIGH_Y - 0.68)

	var gorge_spray := HD2DLib.make_sea_spray_particles(Vector3(0.95, 0.25, 0.55), 26)
	gorge_spray.position = to_3d(Vector2(494.0, 526.0), LOW_WATER_Y + 0.18)
	root.add_child(gorge_spray)

	var creek_spray := HD2DLib.make_sea_spray_particles(Vector3(0.80, 0.20, 0.48), 20)
	creek_spray.position = to_3d(Vector2(1858.0, 462.0), HIGH_Y - 0.52)
	root.add_child(creek_spray)

	# Elevated Stone Causeway Bridge at Obsidian Hollow (468, 254, 128, 114)
	_add_ground_slab(root, STONE_BRIDGE_RECT, HIGH_Y + 0.08, 0.26, TEX_HARBOR_COBBLE, 0.68, Color(0.92, 0.92, 0.96))
	for px: float in [484.0, 578.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.44, 1.45, STONE_BRIDGE_RECT.size.y / PX_PER_M + 0.16), TEX_STONE, 0.72, 0.90)
		pier.position = to_3d(Vector2(px, STONE_BRIDGE_RECT.get_center().y), HIGH_Y - 0.66)
		root.add_child(pier)
	for py: float in [STONE_BRIDGE_RECT.position.y + 6.0, STONE_BRIDGE_RECT.end.y - 6.0]:
		var parapet := HD2DLib.make_textured_box(Vector3(STONE_BRIDGE_RECT.size.x / PX_PER_M, 0.36, 0.24), TEX_STONE, 0.78, 0.90)
		parapet.position = to_3d(Vector2(STONE_BRIDGE_RECT.get_center().x, py), HIGH_Y + 0.26)
		root.add_child(parapet)

	# Lower Timber Footbridge at West Crossing (480, 1286, 128, 114)
	_add_ground_slab(root, TIMBER_BRIDGE_RECT, 0.08, 0.20, TEX_OAK, 0.72, Color(0.90, 0.84, 0.72))
	for px: float in [496.0, 592.0]:
		var tpier := HD2DLib.make_textured_box(Vector3(0.36, 1.40, TIMBER_BRIDGE_RECT.size.y / PX_PER_M + 0.10), TEX_TIMBER, 0.75, 0.90)
		tpier.position = to_3d(Vector2(px, TIMBER_BRIDGE_RECT.get_center().y), -0.62)
		root.add_child(tpier)
	for py: float in [TIMBER_BRIDGE_RECT.position.y + 6.0, TIMBER_BRIDGE_RECT.end.y - 6.0]:
		var rail := HD2DLib.make_textured_box(Vector3(TIMBER_BRIDGE_RECT.size.x / PX_PER_M, 0.28, 0.18), TEX_TIMBER, 0.80, 0.88)
		rail.position = to_3d(Vector2(TIMBER_BRIDGE_RECT.get_center().x, py), 0.22)
		root.add_child(rail)

	# Separate bank landing pads on either side of Gorge & Creek winches (water channel stays open!)
	_add_ground_slab(root, Rect2(382, 796, 62, 48), 0.04, 0.18, TEX_TIMBER, 0.75, Color(0.84, 0.76, 0.64))
	_add_ground_slab(root, Rect2(574, 816, 62, 48), 0.04, 0.18, TEX_TIMBER, 0.75, Color(0.84, 0.76, 0.64))
	_add_ground_slab(root, Rect2(2126, 592, 54, 52), HIGH_Y + 0.04, 0.18, TEX_TIMBER, 0.75, Color(0.84, 0.76, 0.64))
	_add_ground_slab(root, Rect2(2118, 434, 54, 52), HIGH_Y + 0.04, 0.18, TEX_TIMBER, 0.75, Color(0.84, 0.76, 0.64))


static func _build_clearings_and_trails(root: Node3D, region_ref) -> void:
	if region_ref == null:
		return

	# Clearings & dirt trails are organically splat-blended onto WildsTerrainSurface;
	# only the Watchtower Outpost cobblestone forecourt is emitted as a feathered patch.
	for cl: Dictionary in region_ref.clearings:
		if str(cl.get("surface", "needle")) != "cobble":
			continue
		var cpos: Vector2 = cl.get("pos", Vector2.ZERO)
		var rad_px: float = float(cl.get("r", 120.0))
		var size_m: float = (rad_px * 1.45) / PX_PER_M
		var patch := TerrainSplat.make_feathered_patch_mesh(
			to_3d(cpos, plateau_y_at(cpos) + 0.014),
			Vector2(size_m, size_m),
			TEX_FLEMISH_COBBLE,
			0.56,
			Color(0.92, 0.92, 0.95),
			0.36
		)
		root.add_child(patch)


static func _build_escarpment_ridge(root: Node3D, region_ref, assets_ref) -> void:
	if region_ref == null:
		return
	var rpts: PackedVector2Array = region_ref.ridge_pts
	var waterfall_gap := Rect2(455.0, 455.0, 86.0, 86.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8821

	# Sculpted granite cliff-face rock buttresses whose tops sit flush at HIGH_Y (level with the eastern/northern plateau)
	for i in range(rpts.size() - 1):
		var a := rpts[i]
		var b := rpts[i + 1]
		var delta := b - a
		var slen := delta.length()
		if slen < 4.0:
			continue
		var dir := delta / slen
		var is_horiz := absf(dir.x) > absf(dir.y)
		# Tuck buttress faces tightly into the cliff drop so their tops sit flush below/at HIGH_Y
		var lower_off := Vector2(0.0, 5.0) if is_horiz else Vector2(-5.0, 0.0)
		var count := maxi(1, int(ceilf(slen / 44.0)))
		for k in range(count):
			var frac := (float(k) + 0.5) / float(count)
			var bp := a.lerp(b, frac) + lower_off + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
			if waterfall_gap.has_point(bp):
				continue
			var rock_w := rng.randf_range(1.25, 1.75)
			var rock_d := rng.randf_range(0.85, 1.15)
			var rock_top := HIGH_Y - rng.randf_range(0.01, 0.08)
			var rock_bot := -0.22
			var rock_h := rock_top - rock_bot
			var buttress := HD2DLib.make_textured_box(Vector3(rock_w, rock_h, rock_d), TEX_STONE, 0.65, 0.92, Color(0.84, 0.86, 0.90))
			buttress.position = to_3d(bp, rock_bot + rock_h * 0.5)
			buttress.rotation.y = -delta.angle() + rng.randf_range(-0.12, 0.12)
			root.add_child(buttress)

	# Scree boulders resting at the lower basin toe of the cliff
	if assets_ref != null:
		var rock_tex: Texture2D = assets_ref.get_tex("prop_cliff_rock.png")
		if rock_tex != null:
			for idx in range(region_ref.ridge_rocks.size()):
				if idx % 2 != 0:
					continue
				var rk: Dictionary = region_ref.ridge_rocks[idx]
				var base_p := Vector2(rk["pos"])
				if waterfall_gap.has_point(base_p):
					continue
				var toe_off := Vector2(0.0, 32.0) if base_p.y < 515.0 else Vector2(-26.0, 0.0)
				var toe_pos := base_p + toe_off
				var rspr := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.048, true)
				rspr.flip_h = bool(rk.get("flip", false))
				rspr.position = to_3d(toe_pos, 0.0)
				root.add_child(rspr)


static func _build_outpost_and_landmarks(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if region_ref == null:
		return
	var op: Vector2 = region_ref.OUTPOST_POS
	var out_rect := Rect2(op - Vector2(84, 96), Vector2(168, 86))
	var op_y := ground_y_at(op)

	# Watchtower Outpost Keep 3D facade sitting on the elevated plateau
	var keep := Node3D.new()
	keep.name = "WatchtowerOutpost"
	keep.position = to_3d(out_rect.get_center(), op_y)
	root.add_child(keep)

	var w: float = out_rect.size.x / PX_PER_M
	var d: float = out_rect.size.y / PX_PER_M
	var base := HD2DLib.make_textured_box(Vector3(w, 1.85, d), TEX_STONE, 0.65, 0.90)
	base.position = Vector3(0.0, 0.925, 0.0)
	keep.add_child(base)

	var upper := HD2DLib.make_textured_box(Vector3(w + 0.20, 1.45, d + 0.20), TEX_PLASTER, 0.62, 0.86)
	upper.position = Vector3(0.0, 2.55, 0.0)
	keep.add_child(upper)

	var roof := HD2DLib.make_textured_box(Vector3(w + 0.45, 0.85, d + 0.45), TEX_SLATE_ROOF, 0.68, 0.84)
	roof.position = Vector3(0.0, 3.65, 0.0)
	keep.add_child(roof)
	HD2DLib.add_landmark_turrets_and_buttresses(keep, Vector3(w, 3.3, d), TEX_STONE, TEX_SLATE_ROOF, 4, true)

	var door := HD2DLib.make_textured_box(Vector3(0.95, 1.48, 0.12), TEX_TIMBER, 0.85, 0.86)
	door.position = Vector3(0.0, 0.74, d * 0.5 + 0.02)
	keep.add_child(door)

	# Warm glowing watchtower windows
	for wx: float in [-w * 0.32, w * 0.32]:
		var win := HD2DLib.make_color_box(Vector3(0.46, 0.56, 0.05), Color(0.85, 0.58, 0.22), 0.28, Color(1.0, 0.74, 0.34), 1.9, 0.05)
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		win.position = Vector3(wx, 2.55, d * 0.5 + 0.12)
		keep.add_child(win)

	handles["outpost_light_pos"] = to_3d(op + Vector2(0, 24), op_y + 1.45)

	if assets_ref == null:
		return

	# Clue Tracks (upright 3D cairn/track marker)
	var claw_tex: Texture2D = assets_ref.get_tex("prop_claw_tracks.png", "prop_scorched_clue.png")
	if claw_tex != null:
		var claw_spr := HD2DLib.make_sprite3d(claw_tex, "prop_claw_tracks.png", 0.050, false)
		claw_spr.position = to_3d(region_ref.CLUE_TRACKS_POS, ground_y_at(region_ref.CLUE_TRACKS_POS) + 0.02)
		root.add_child(claw_spr)

	# Ballista Wreck / Courier Cart (toggled in stage sync when has_forest_map changes)
	var cart_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_ballista_wreck.png", "prop_scorched_clue.png"), "prop_ballista_wreck.png", 0.056, true)
	cart_spr.position = to_3d(region_ref.CLUE_CART_POS, ground_y_at(region_ref.CLUE_CART_POS))
	root.add_child(cart_spr)
	handles["clue_cart_spr"] = cart_spr

	# Cairns & Two-Horn Boulder
	var cairn_tex: Texture2D = assets_ref.get_tex("prop_cairn_stone.png")
	if cairn_tex != null:
		for c_pt: Vector2 in [region_ref.CAIRN_1_POS + Vector2(-58, -56), region_ref.FIRE_BETA_POS + Vector2(68, -52), region_ref.FROST_DEAD_POS + Vector2(-30, -48)]:
			var cspr := HD2DLib.make_sprite3d(cairn_tex, "prop_cairn_stone.png", 0.052, true)
			cspr.position = to_3d(c_pt, ground_y_at(c_pt))
			root.add_child(cspr)

	var rock_tex: Texture2D = assets_ref.get_tex("prop_cliff_rock.png")
	if rock_tex != null:
		var bh_pos: Vector2 = region_ref.BOULDER_2HORN_POS + Vector2(56, -54)
		var bh1 := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.062, true)
		bh1.position = to_3d(bh_pos + Vector2(-10, 0), ground_y_at(bh_pos + Vector2(-10, 0)))
		root.add_child(bh1)
		var bh2 := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.054, true)
		bh2.position = to_3d(bh_pos + Vector2(14, -4), ground_y_at(bh_pos + Vector2(14, -4)))
		root.add_child(bh2)

	# Winch posts seated on bank landing pads
	var winch_tex: Texture2D = assets_ref.get_tex("prop_winch_post.png")
	if winch_tex != null:
		for wpost: Vector2 in [region_ref.GORGE_WINCH_W, region_ref.GORGE_WINCH_E, region_ref.CREEK_WINCH_S, region_ref.CREEK_WINCH_N]:
			var wspr := HD2DLib.make_sprite3d(winch_tex, "prop_winch_post.png", 0.052, true)
			wspr.position = to_3d(wpost, ground_y_at(wpost) + 0.04)
			root.add_child(wspr)

	# Toggleable Brambles & Hollow Gate Storm-Roots
	var bramble_nodes: Dictionary = {}
	var br_tex: Texture2D = assets_ref.get_tex("prop_bramble_thicket_0.png", "prop_bramble_thicket.png")
	for b_info in [["bramble_west", region_ref.BRAMBLE_WEST_POS], ["bramble_shortcut", region_ref.BRAMBLE_SHORTCUT_POS]]:
		var bid: String = b_info[0]
		var bp: Vector2 = b_info[1]
		var b_grp := Node3D.new()
		b_grp.position = to_3d(bp, ground_y_at(bp))
		for idx_b in range(3):
			var sub := HD2DLib.make_sprite3d(br_tex, "prop_bramble_thicket_0.png", 0.054, true)
			sub.position = Vector3(0.0, 0.0, float(idx_b - 1) * 0.72)
			sub.flip_h = (idx_b % 2 == 1)
			b_grp.add_child(sub)
		root.add_child(b_grp)
		bramble_nodes[bid] = b_grp
	handles["bramble_nodes"] = bramble_nodes

	var roots_tex: Texture2D = assets_ref.get_tex("prop_storm_roots.png", "prop_fallen_log.png")
	var hollow_pos := Vector2(532, 306)
	var hollow_spr := HD2DLib.make_sprite3d(roots_tex, "prop_storm_roots.png", 0.058, true)
	hollow_spr.position = to_3d(hollow_pos, ground_y_at(hollow_pos))
	root.add_child(hollow_spr)
	handles["hollow_gate_spr"] = hollow_spr


static func _build_woodland_props_and_fires(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if region_ref == null or assets_ref == null:
		return

	var pine_tex: Texture2D = assets_ref.get_tex("prop_pine_tree.png")
	var dark_tex: Texture2D = assets_ref.get_tex("prop_pine_dark.png", "prop_pine_tree.png")
	for tr: Dictionary in region_ref.forest_trees:
		var use_dark := bool(tr.get("dark", false))
		var tname := "prop_pine_dark.png" if use_dark else "prop_pine_tree.png"
		var sc: float = float(tr.get("scale", 1.0))
		var tpos := Vector2(tr["pos"])
		var tspr := HD2DLib.make_sprite3d(dark_tex if use_dark else pine_tex, tname, 0.068 * sc, true)
		tspr.flip_h = bool(tr.get("flip", false))
		tspr.position = to_3d(tpos, plateau_y_at(tpos) - 0.02)
		root.add_child(tspr)

	var rock_tex: Texture2D = assets_ref.get_tex("prop_cliff_rock.png")
	if rock_tex != null:
		for rk: Dictionary in region_ref.forest_rocks:
			var sc: float = float(rk.get("scale", 1.0))
			var rpos := Vector2(rk["pos"])
			var rspr := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.048 * sc, true)
			rspr.position = to_3d(rpos, plateau_y_at(rpos) - 0.02)
			root.add_child(rspr)

	var log_tex: Texture2D = assets_ref.get_tex("prop_fallen_log.png")
	if log_tex != null:
		for lg: Dictionary in region_ref.forest_logs:
			var lpos := Vector2(lg["pos"])
			var lspr := HD2DLib.make_sprite3d(log_tex, "prop_fallen_log.png", 0.048, true)
			lspr.flip_h = bool(lg.get("flip", false))
			lspr.position = to_3d(lpos, plateau_y_at(lpos))
			root.add_child(lspr)

	var fern_tex: Texture2D = assets_ref.get_tex("prop_fern_cluster.png")
	if fern_tex != null:
		for fn: Dictionary in region_ref.forest_ferns:
			var sc: float = float(fn.get("scale", 1.0))
			var fpos := Vector2(fn["pos"])
			var fspr := HD2DLib.make_sprite3d(fern_tex, "prop_fern_cluster.png", 0.040 * sc, false)
			fspr.flip_h = bool(fn.get("flip", false))
			fspr.position = to_3d(fpos, plateau_y_at(fpos))
			root.add_child(fspr)

	# 3 Campfires (animated sprite + ember particles + soft halo + pooled light candidate)
	var fire_sprites: Array[Sprite3D] = []
	var fire_light_specs: Array = []
	var fire_positions: Array[Vector2] = [region_ref.FIRE_0_POS, region_ref.FIRE_ALPHA_POS, region_ref.FIRE_BETA_POS]
	for fi in range(fire_positions.size()):
		var fp := fire_positions[fi]
		var fy := ground_y_at(fp)
		var fspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_campfire_0.png"), "prop_campfire_0.png", 0.052, true, 0.35)
		fspr.position = to_3d(fp, fy)
		root.add_child(fspr)
		fire_sprites.append(fspr)

		var halo := HD2DLib.make_soft_glow_halo(to_3d(fp, fy + 0.45), 1.15, Color(1.0, 0.58, 0.18), 0.26)
		root.add_child(halo)

		var embers := HD2DLib.make_ember_particles(Vector3(0.24, 0.20, 0.24), 24)
		embers.position = to_3d(fp, fy + 0.35)
		root.add_child(embers)

		fire_light_specs.append({
			"pos": to_3d(fp, fy + 0.85),
			"color": Color(1.0, 0.64, 0.26),
			"energy": 3.4,
			"range": 10.5,
			"attenuation": 1.4,
			"flicker_phase": float(fi) * 1.3,
			"flicker_amp": 0.12,
			"priority_bias": 2.4,
		})
	handles["fire_sprites"] = fire_sprites
	handles["fire_light_specs"] = fire_light_specs

	# Ambient woodland fireflies spanning both lower basin and elevated plateau
	var ff := HD2DLib.make_firefly_particles(Vector3(24.0, 2.6, 18.0), 64)
	ff.position = Vector3(0.0, 1.9, 0.0)
	root.add_child(ff)
