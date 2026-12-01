extends RefCounted

## Procedural 3D diorama builder for Haunted Old Heverlee Woods (`old_heverlee`).
## Converts the 2200x1500 woodland, Zoet Water Creek, West stepping ford,
## East rope grapple posts, Parents' Ambush Glade, Inquisitor Scout Ridge,
## Dry Bramble Shrine entrance, and SE Overlook Campfire into an Octopath-style HD-2D diorama.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const TerraceBuilder := preload("res://scripts/hd2d/HD2DTerraceMeshBuilder.gd")
const FoliageScatter := preload("res://scripts/hd2d/HD2DFoliageScatter.gd")
const MapData := preload("res://scripts/regions/OldHeverleeMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1100.0, 750.0)
const WATER_Y := -1.40
const UPPER_CREEK_Y := -0.55
const WATERFALL_X_2D := 656.0
const OVERLOOK_TERRACE_Y := 1.40

const CREEK_RECT := Rect2(-1400.0, 756.0, 5000.0, 84.0)
const OVERLOOK_TERRACE_RECT := Rect2(1748.0, 1064.0, 300.0, 276.0)
const OVERLOOK_STAIR_WEST_RECT := Rect2(1652.0, 1108.0, 96.0, 82.0)
const OVERLOOK_STAIR_EAST_RECT := Rect2(2048.0, 1056.0, 68.0, 72.0)
const KESTREL_LEDGE_RECT := Rect2(1856.0, 1106.0, 76.0, 48.0)
const GRAPPLE_BRIDGE_RECT := Rect2(1504.0, 742.0, 72.0, 112.0)

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"


static func ground_y_at(p2d: Vector2) -> float:
	if KESTREL_LEDGE_RECT.has_point(p2d):
		return OVERLOOK_TERRACE_Y + 0.14
	if OVERLOOK_TERRACE_RECT.has_point(p2d):
		return OVERLOOK_TERRACE_Y
	if OVERLOOK_STAIR_WEST_RECT.has_point(p2d):
		var tw: float = clampf((p2d.x - OVERLOOK_STAIR_WEST_RECT.position.x) / maxf(1.0, OVERLOOK_STAIR_WEST_RECT.size.x), 0.0, 1.0)
		return lerpf(0.0, OVERLOOK_TERRACE_Y, tw)
	if OVERLOOK_STAIR_EAST_RECT.has_point(p2d):
		var te: float = clampf((OVERLOOK_STAIR_EAST_RECT.end.x - p2d.x) / maxf(1.0, OVERLOOK_STAIR_EAST_RECT.size.x), 0.0, 1.0)
		return lerpf(0.0, OVERLOOK_TERRACE_Y, te)
	for fs: Rect2 in MapData.get_ford_stones():
		if fs.has_point(p2d):
			return 0.04
	if p2d.y >= 756.0 and p2d.y <= 840.0:
		if GRAPPLE_BRIDGE_RECT.has_point(p2d):
			return 0.14
		return UPPER_CREEK_Y if p2d.x < WATERFALL_X_2D else WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, _region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = root.get_meta("open_world_chunk", false)
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.14, 0.19, 0.28),
			Color(0.36, 0.40, 0.48),
			Color(0.24, 0.28, 0.34),
			0.84,
			Color(0.94, 0.92, 0.86),
			0.0028
		)
	else:
		handles["env_pack"] = {}

	_build_terrain_and_creek(root, is_ow)
	_build_trails_and_ford(root)
	_build_landmarks_and_foliage(root, assets_ref, handles)
	return handles


static func _add_ground_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material() -> ShaderMaterial:
	var splat_rect := Rect2(-120.0, -120.0, 2440.0, 1740.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 192)

	# Ch 1 (G): Woodland moss mottling + fern pockets + lush creek verges
	sc.paint_mottle(1, 0.68, 0.005, 0.46, 419)
	for fp: Vector2 in MapData.get_cover_ferns():
		sc.paint_circle(fp, 38.0, 1, 0.80, 48.0)
	sc.paint_rect(Rect2(-120.0, 700.0, 2440.0, 56.0), 1, 0.82, 66.0, 14.0)
	sc.paint_rect(Rect2(-120.0, 840.0, 2440.0, 56.0), 1, 0.82, 66.0, 14.0)

	# Ch 0 (R): Organic dirt trails + Ambush Glade & Scout Cipher clearings + Shrine/Overlook dirt skirts
	for tr: Rect2 in MapData.get_dirt_trails():
		sc.paint_rect(tr, 0, 1.0, 68.0, 38.0)
	sc.paint_circle(MapData.AMBUSH_STUMP_POS, 74.0, 0, 0.96, 76.0)
	sc.paint_circle(MapData.CIPHER_TABLE_POS, 62.0, 0, 0.90, 68.0)
	sc.paint_rect(Rect2(1078.0, 1020.0, 124.0, 96.0).grow(24.0), 0, 0.65, 56.0, 32.0)
	sc.paint_rect(Rect2(1790.0, 1110.0, 150.0, 118.0).grow(24.0), 0, 0.65, 56.0, 32.0)
	sc.erase_rect(CREEK_RECT, 0, 24.0, 8.0)

	# Ch 2 (B): Muddy Zoet Water Creek banks + scorched earth around Ambush Stump
	sc.paint_rect(Rect2(-120.0, 736.0, 2440.0, 28.0), 2, 0.95, 56.0, 10.0)
	sc.paint_rect(Rect2(-120.0, 832.0, 2440.0, 28.0), 2, 0.95, 56.0, 10.0)
	sc.erase_rect(Rect2(504.0, 736.0, 112.0, 124.0), 2, 28.0, 10.0)
	sc.paint_circle(MapData.AMBUSH_STUMP_POS, 46.0, 2, 0.85, 64.0)

	# Ch 3 (A): Sandstone ruins apron at Shrine doorway & SE Overlook
	sc.paint_rect(Rect2(1078.0, 1020.0, 124.0, 96.0), 3, 0.96, 56.0, 32.0)
	sc.paint_rect(Rect2(1790.0, 1110.0, 150.0, 118.0), 3, 0.92, 56.0, 32.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_PINE_NEEDLES,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_MOSS,
		"tex_b": TEX_PEAT,
		"tex_a": TEX_STONE,
		"tint_base": Color(0.92, 0.96, 0.88),
		"tint_r": Color(0.94, 0.88, 0.80),
		"tint_g": Color(0.84, 0.94, 0.80),
		"tint_b": Color(0.55, 0.48, 0.40),
		"tint_a": Color(0.84, 0.82, 0.76),
		"uv_base": 0.46,
		"uv_r": 0.56,
		"uv_g": 0.48,
		"uv_b": 0.58,
		"uv_a": 0.66,
		"side_layer": 3,
		"wet_layer": 3,
		"wobble_world_m": 1.50,
		"edge_noise_amp": 0.40,
		"blend_sharpness": 0.56,
		"fusion_softness": 0.68,
		"seam_tint_amp": 0.16,
		"dist_anti_moire": 0.72,
		"macro_var_amp": 0.16,
	})


static func _build_terrain_and_creek(root: Node3D, is_ow: bool = false) -> void:
	# Deepened sunken Zoet Water Creek peat bed
	var bed_rect := Rect2(0.0, 744.0, 2200.0, 108.0) if is_ow else Rect2(-1600.0, 744.0, 5400.0, 108.0)
	_add_ground_slab(root, bed_rect, -2.05, 0.45, TEX_PEAT, 0.48, Color(0.28, 0.34, 0.36))

	# Upper western creek pool (west of waterfall at x = 656, y_3d = -0.55m)
	var west_x0: float = 0.0 if is_ow else -1400.0
	var west_pool := Rect2(west_x0, 756.0, WATERFALL_X_2D - west_x0, 84.0)
	var upper_water := HD2DLib.make_water_plane(
		Vector2(west_pool.size.x / PX_PER_M, west_pool.size.y / PX_PER_M),
		Color(0.07, 0.19, 0.28),
		Color(0.16, 0.34, 0.46),
		Color(0.46, 0.68, 0.76)
	)
	upper_water.position = to_3d(west_pool.get_center(), UPPER_CREEK_Y)
	root.add_child(upper_water)

	# Rocky weir drop + animated white-foam waterfall curtain just east of West Stepping Ford
	_add_ground_slab(root, Rect2(WATERFALL_X_2D - 20.0, 756.0, 22.0, 84.0), UPPER_CREEK_Y - 0.06, 1.45, TEX_STONE, 0.70, Color(0.64, 0.66, 0.64))
	TerraceBuilder.build_waterfall_curtain_3d(
		root,
		Vector2(WATERFALL_X_2D, 838.0),
		Vector2(WATERFALL_X_2D, 758.0),
		UPPER_CREEK_Y,
		WATER_Y,
		to_3d
	)

	# Lower eastern Zoet Water Creek gorge water plane (y_3d = -1.40m)
	var east_x1: float = 2200.0 if is_ow else 3600.0
	var east_pool := Rect2(WATERFALL_X_2D, 756.0, east_x1 - WATERFALL_X_2D, 84.0)
	var water := HD2DLib.make_water_plane(
		Vector2(east_pool.size.x / PX_PER_M, east_pool.size.y / PX_PER_M),
		Color(0.05, 0.14, 0.22),
		Color(0.14, 0.28, 0.40),
		Color(0.42, 0.64, 0.74)
	)
	water.position = to_3d(east_pool.get_center(), WATER_Y)
	root.add_child(water)

	# Expansive splat-blended woodland terrain (clamped cleanly in open-world chunk mode)
	var splat_mat := _build_splat_material()
	var north_slab := Rect2(0.0, 0.0, 2200.0, 756.0) if is_ow else Rect2(-1600.0, -1600.0, 5400.0, 2356.0)
	var south_slab := Rect2(0.0, 840.0, 2200.0, 660.0) if is_ow else Rect2(-1600.0, 840.0, 5400.0, 2260.0)
	_add_ground_slab(root, north_slab, 0.0, 2.25, TEX_PINE_NEEDLES, 0.46, Color(0.92, 0.96, 0.88)).material_override = splat_mat
	_add_ground_slab(root, south_slab, 0.0, 2.25, TEX_PINE_NEEDLES, 0.46, Color(0.92, 0.96, 0.88)).material_override = splat_mat

	# Stepped Zoet Water Creek Rocky Gorge: 2 crisp rocky strata ledges (0.0m -> -0.70m -> -1.75m)
	var creek_height_fn := func(cp: Vector2) -> float:
		if cp.y < 756.0 or cp.y > 840.0:
			return -0.02
		if cp.y < 778.0 or cp.y > 818.0:
			return -0.70
		return -1.75
	TerraceBuilder.build_stepped_terrace_chunk(
		root,
		Rect2(0.0, 728.0, 2200.0, 140.0),
		24.0,
		creek_height_fn,
		to_3d,
		{
			"name_prefix": "ZoetCreekGorge",
			"use_rock_cliffs": true,
			"cliff_threshold_m": 0.42,
			"skip_rect": Rect2(502.0, 742.0, 120.0, 112.0), # Keep West stepping ford clean
			"use_default_ramp_fn": false,
			"lip_outset_m": 0.16,
			"lip_skirt_m": 0.22,
			"cliff_jitter_m": 0.10,
			"color_fn": func(_cp: Vector2, h: float) -> Color:
				return Color(0.62, 0.74, 0.58) if h > -0.2 else Color(0.52, 0.56, 0.54),
		}
	)

	# Elevated Southern Cliffside Overlook Bluff (+1.40m fluted cliff + overhanging mossy turf lip)
	var overlook_height_fn := func(cp: Vector2) -> float:
		if OVERLOOK_TERRACE_RECT.has_point(cp):
			return OVERLOOK_TERRACE_Y
		if OVERLOOK_STAIR_WEST_RECT.has_point(cp):
			var tw: float = clampf((cp.x - OVERLOOK_STAIR_WEST_RECT.position.x) / maxf(1.0, OVERLOOK_STAIR_WEST_RECT.size.x), 0.0, 1.0)
			return lerpf(-0.04, OVERLOOK_TERRACE_Y, tw)
		if OVERLOOK_STAIR_EAST_RECT.has_point(cp):
			var te: float = clampf((OVERLOOK_STAIR_EAST_RECT.end.x - cp.x) / maxf(1.0, OVERLOOK_STAIR_EAST_RECT.size.x), 0.0, 1.0)
			return lerpf(-0.04, OVERLOOK_TERRACE_Y, te)
		return -0.04
	var overlook_ramp_fn := func(cp: Vector2) -> bool:
		return OVERLOOK_STAIR_WEST_RECT.grow(8.0).has_point(cp) or OVERLOOK_STAIR_EAST_RECT.grow(8.0).has_point(cp)
	TerraceBuilder.build_stepped_terrace_chunk(
		root,
		Rect2(1630.0, 1020.0, 510.0, 360.0),
		34.0,
		overlook_height_fn,
		to_3d,
		{
			"name_prefix": "HeverleeOverlookBluff",
			"use_rock_cliffs": false,
			"cliff_threshold_m": 0.55,
			"is_ramp_fn": overlook_ramp_fn,
			"use_default_ramp_fn": false,
			"lip_outset_m": 0.18,
			"lip_skirt_m": 0.25,
			"cliff_jitter_m": 0.12,
			"color_fn": func(_cp: Vector2, h: float) -> Color:
				return Color(0.68, 0.78, 0.60) if h > 0.5 else Color(0.66, 0.74, 0.58),
		}
	)

	# Carved timber retaining steps ascending the SE Overlook Bluff (West & East approaches)
	TerraceBuilder.build_timber_steps_3d(root, OVERLOOK_STAIR_WEST_RECT, Vector2.RIGHT, 0.0, OVERLOOK_TERRACE_Y, to_3d, PX_PER_M)
	TerraceBuilder.build_timber_steps_3d(root, OVERLOOK_STAIR_EAST_RECT, Vector2.LEFT, 0.0, OVERLOOK_TERRACE_Y, to_3d, PX_PER_M)

	# 3D treeline perimeter ridges at ±55m (no 2D horizon sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 55.0, 55.0, Color(0.09, 0.15, 0.14))


static func _build_trails_and_ford(root: Node3D) -> void:
	# 3 West stepping ford stone slabs spanning Zoet Water Creek (deepened foundations)
	for fs: Rect2 in MapData.get_ford_stones():
		_add_ground_slab(root, fs, 0.04, 1.85, TEX_STONE, 0.72, Color(0.88, 0.90, 0.92))

	# Elevated timber plank bridge deck with wooden guardrails at the East rope-grapple crossing
	TerraceBuilder.build_gorge_plank_bridge_3d(root, GRAPPLE_BRIDGE_RECT, 0.14, to_3d, PX_PER_M, false)

	# Raised SE Overlook stone ledge atop the +1.40m Cliffside Bluff (Kestrel's roost)
	_add_ground_slab(root, KESTREL_LEDGE_RECT, OVERLOOK_TERRACE_Y + 0.14, 0.20, TEX_STONE, 0.72, Color(0.82, 0.84, 0.86))


static func _build_landmarks_and_foliage(root: Node3D, assets_ref, handles: Dictionary) -> void:
	if assets_ref == null:
		return

	# 33 canonical forest trees + rich Octopath layered pixel-art pines & oaks
	var tree_placements: Array[Dictionary] = []
	var raw_trees: Array[Dictionary] = MapData.get_tree_positions()
	for i in range(raw_trees.size()):
		var tr: Dictionary = raw_trees[i]
		var tp := Vector2(tr["pos"])
		var is_pine := bool(tr["pine"])
		tree_placements.append({
			"pos": to_3d(tp, ground_y_at(tp)),
			"kind": "pine" if is_pine else "oak",
			"scale": 0.94 + 0.30 * absf(sin(float(i) * 1.61)),
			"yaw": fmod(float(i) * 2.09, TAU),
			"tint": Color(0.86, 0.94, 0.88) if is_pine else Color(0.94, 0.96, 0.86),
		})
	# Extra woodland framing pines along perimeter ridges
	var ridge_trees: Array[Vector2] = [
		Vector2(100, 100), Vector2(260, 86), Vector2(440, 96), Vector2(620, 82), Vector2(800, 92),
		Vector2(1380, 92), Vector2(1600, 96), Vector2(1840, 88), Vector2(2060, 110),
		Vector2(110, 1380), Vector2(340, 1390), Vector2(580, 1410), Vector2(820, 1400),
		Vector2(1120, 1390), Vector2(1460, 1410), Vector2(1740, 1420), Vector2(2090, 1400),
	]
	for ri in range(ridge_trees.size()):
		var rtp: Vector2 = ridge_trees[ri]
		tree_placements.append({
			"pos": to_3d(rtp, ground_y_at(rtp)),
			"kind": "pine" if (ri % 4 != 0) else "oak",
			"scale": 1.02 + 0.32 * absf(cos(float(ri) * 1.37)),
			"yaw": fmod(float(ri) * 1.83, TAU),
			"tint": Color(0.82, 0.92, 0.86),
		})
	FoliageScatter.build_octopath_trees_multimesh(root, tree_placements, "HeverleeOctoTrees")

	# Canonical cover ferns + dense terrace-aware woodland flora (ferns, wildflowers, grass, bushes, cliff fringes, reeds)
	var cover_flora: Array[Dictionary] = []
	var cover_ferns: Array[Vector2] = MapData.get_cover_ferns()
	for fi in range(cover_ferns.size()):
		var fp: Vector2 = cover_ferns[fi]
		cover_flora.append({
			"pos": to_3d(fp, ground_y_at(fp)),
			"kind": "fern",
			"scale": 0.96 + 0.28 * absf(sin(float(fi) * 1.91)),
			"yaw": fmod(float(fi) * 2.31, TAU),
			"tint": Color(0.88, 0.96, 0.86),
		})
	FoliageScatter.build_grass_and_flora_multimeshes(root, cover_flora, "HeverleeCoverFerns")

	var trails: Array[Rect2] = MapData.get_dirt_trails()
	var is_road_fn := func(wx: float, wy: float) -> bool:
		var pt := Vector2(wx, wy)
		if OVERLOOK_STAIR_WEST_RECT.grow(12.0).has_point(pt) or OVERLOOK_STAIR_EAST_RECT.grow(12.0).has_point(pt):
			return true
		if GRAPPLE_BRIDGE_RECT.grow(14.0).has_point(pt):
			return true
		for tr_r: Rect2 in trails:
			if tr_r.grow(10.0).has_point(pt):
				return true
		return false
	var is_water_fn := func(wx: float, wy: float) -> bool:
		return wy >= 756.0 and wy <= 840.0
	var is_excl_fn := func(wx: float, wy: float) -> bool:
		var pt := Vector2(wx, wy)
		if MapData.NORTH_PORTAL_RECT.grow(40.0).has_point(pt) or MapData.EAST_MEUSE_PORTAL_RECT.grow(40.0).has_point(pt):
			return true
		if Rect2(1070.0, 1014.0, 140.0, 126.0).has_point(pt): # Shrine entrance & briar clearing
			return true
		if pt.distance_to(MapData.AMBUSH_STUMP_POS) < 58.0 or pt.distance_to(MapData.CIPHER_TABLE_POS) < 52.0:
			return true
		if pt.distance_to(MapData.OVERLOOK_FIRE_POS) < 56.0 or KESTREL_LEDGE_RECT.grow(18.0).has_point(pt):
			return true
		return false
	var h_fn := func(wx: float, wy: float) -> float:
		return ground_y_at(Vector2(wx, wy))
	var to3d_fn := func(wx: float, wy: float, h: float) -> Vector3:
		return to_3d(Vector2(wx, wy), h)

	FoliageScatter.scatter_along_terraces(
		root,
		Rect2(40.0, 40.0, 2120.0, 1420.0),
		58.0,
		h_fn,
		to3d_fn,
		{
			"name_prefix": "HeverleeWoodland",
			"is_road_fn": is_road_fn,
			"is_water_fn": is_water_fn,
			"is_excluded_fn": is_excl_fn,
			"cliff_delta_m": 0.62,
			"probe_px": 36.0,
			"seed": 7741,
			"density": 1.25,
			"spawn_trees": false,
			"spawn_fences": false,
			"biome_tint": Color(0.92, 0.98, 0.90),
		}
	)

	# Batched mossy fallen logs, rustic trail fences & SE Cliffside Overlook guardrails
	var hev_logs: Array[Dictionary] = []
	var log_pts: Array[Vector2] = [Vector2(444, 412), Vector2(660, 578), Vector2(980, 224), Vector2(1260, 646), Vector2(1420, 940), Vector2(1660, 960)]
	for li in range(log_pts.size()):
		var lp: Vector2 = log_pts[li]
		hev_logs.append({
			"pos": to_3d(lp, ground_y_at(lp)),
			"yaw": fmod(float(li) * 1.18 + 0.35, TAU),
			"scale": 0.96 + 0.16 * absf(sin(float(li))),
			"length": 2.4,
			"tint": Color(0.82, 0.88, 0.76),
		})
	var hev_fences: Array[Dictionary] = [
		# SE Cliffside Overlook rim guardrails (North & South edges of +1.4m bluff)
		{"pos": to_3d(Vector2(1802.0, OVERLOOK_TERRACE_RECT.position.y + 10.0), OVERLOOK_TERRACE_Y), "yaw": 0.0, "scale": 0.95, "length": 2.0},
		{"pos": to_3d(Vector2(1896.0, OVERLOOK_TERRACE_RECT.position.y + 10.0), OVERLOOK_TERRACE_Y), "yaw": 0.0, "scale": 0.95, "length": 2.0},
		{"pos": to_3d(Vector2(1988.0, OVERLOOK_TERRACE_RECT.position.y + 10.0), OVERLOOK_TERRACE_Y), "yaw": 0.0, "scale": 0.95, "length": 2.0},
		{"pos": to_3d(Vector2(1804.0, OVERLOOK_TERRACE_RECT.end.y - 12.0), OVERLOOK_TERRACE_Y), "yaw": 0.0, "scale": 0.95, "length": 2.0},
		{"pos": to_3d(Vector2(1898.0, OVERLOOK_TERRACE_RECT.end.y - 12.0), OVERLOOK_TERRACE_Y), "yaw": 0.0, "scale": 0.95, "length": 2.0},
		{"pos": to_3d(Vector2(1992.0, OVERLOOK_TERRACE_RECT.end.y - 12.0), OVERLOOK_TERRACE_Y), "yaw": 0.0, "scale": 0.95, "length": 2.0},
		# Creek trail overlook fences near West Ford & East Gorge Bridge
		{"pos": to_3d(Vector2(452.0, 742.0), 0.0), "yaw": 0.0, "scale": 0.92, "length": 2.0},
		{"pos": to_3d(Vector2(678.0, 742.0), 0.0), "yaw": 0.0, "scale": 0.92, "length": 2.0},
		{"pos": to_3d(Vector2(1448.0, 742.0), 0.0), "yaw": 0.0, "scale": 0.92, "length": 2.0},
		{"pos": to_3d(Vector2(1624.0, 742.0), 0.0), "yaw": 0.0, "scale": 0.92, "length": 2.0},
	]
	var hev_signs: Array[Dictionary] = [
		{"pos": to_3d(Vector2(1042.0, 420.0), 0.0), "yaw": 0.45, "scale": 0.95},
		{"pos": to_3d(Vector2(1612.0, 1094.0), 0.0), "yaw": -0.35, "scale": 0.95},
	]
	FoliageScatter.build_rustic_dressing_multimesh(root, hev_fences, hev_logs, hev_signs, "HeverleeRusticDressing")

	# East Rope Grapple Posts
	for rp: Vector2 in [MapData.ROPE_POST_N, MapData.ROPE_POST_S]:
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_winch_post.png", "prop_rigging_post.png"), "prop_winch_post.png", 0.052, true, 0.16, true, true, 0.30, 0.20)
		pspr.position = to_3d(rp, ground_y_at(rp))
		root.add_child(pspr)

	# Parents' Ambush Glade stump & shattered yew bow (scorched earth splatted onto floor)
	var bow_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_parents_ambush_bow.png"), "prop_parents_ambush_bow.png", 0.054, true, 0.0, true, true, 0.42, 0.28)
	bow_spr.position = to_3d(MapData.AMBUSH_STUMP_POS, 0.0)
	root.add_child(bow_spr)
	var ambush_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.AMBUSH_STUMP_POS, 0.52), 0.85, Color(0.96, 0.80, 0.30), 0.32)
	root.add_child(ambush_halo)
	handles["ambush_halo"] = ambush_halo
	for r_off: Vector2 in [Vector2(-40, 0), Vector2(45, -20), Vector2(180, 190)]:
		root.add_child(HD2DLib.make_god_ray_beam(to_3d(MapData.AMBUSH_STUMP_POS + r_off, 2.2), 3.8, 0.78, Color(0.84, 0.92, 1.0, 0.09)))

	# Scout Cipher Table
	var tbl_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_map_table.png"), "prop_map_table.png", 0.054, true, 0.0, true, true, 0.46, 0.30)
	tbl_spr.position = to_3d(MapData.CIPHER_TABLE_POS, 0.0)
	root.add_child(tbl_spr)

	# Recessed Shrine Archway (3D stone surround + archway sprite)
	var arch_ctr := MapData.SHRINE_DOOR_RECT.get_center()
	for side_x: float in [MapData.SHRINE_DOOR_RECT.position.x - 10.0, MapData.SHRINE_DOOR_RECT.end.x + 10.0]:
		var pillar := HD2DLib.make_textured_box(Vector3(0.55, 2.15, 0.85), TEX_STONE, 0.78, 0.90)
		pillar.position = to_3d(Vector2(side_x, arch_ctr.y), 1.075)
		root.add_child(pillar)
	var lintel := HD2DLib.make_textured_box(Vector3(MapData.SHRINE_DOOR_RECT.size.x / PX_PER_M + 1.25, 0.55, 0.95), TEX_STONE, 0.78, 0.90)
	lintel.position = to_3d(Vector2(arch_ctr.x, arch_ctr.y), 2.15)
	root.add_child(lintel)
	var arch_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_entrance.png"), "prop_shrine_entrance.png", 0.062, true, 0.12)
	arch_spr.position = to_3d(Vector2(arch_ctr.x, MapData.SHRINE_DOOR_RECT.end.y - 6.0), 0.0)
	root.add_child(arch_spr)

	# Toggleable Dry Bramble Thicket
	var briar_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_bramble_thicket.png"), "prop_bramble_thicket.png", 0.064, true, 0.0, true, true, 0.65, 0.36)
	briar_spr.position = to_3d(MapData.BRIAR_POS, 0.0)
	briar_spr.visible = not GameState.heverlee_briar_burned
	root.add_child(briar_spr)
	handles["briar_spr"] = briar_spr

	# SE Overlook Campfire + animated sprite + ember particles + soft halo
	var fire_y := ground_y_at(MapData.OVERLOOK_FIRE_POS)
	var fire_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_campfire_0.png"), "prop_campfire_0.png", 0.052, true, 0.65, true, true, 0.38, 0.26)
	fire_spr.position = to_3d(MapData.OVERLOOK_FIRE_POS, fire_y)
	root.add_child(fire_spr)
	handles["fire_spr"] = fire_spr

	var fire_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.OVERLOOK_FIRE_POS, fire_y + 0.42), 0.72, Color(1.0, 0.72, 0.28), 0.32)
	root.add_child(fire_halo)
	handles["fire_halo"] = fire_halo

	var embers := HD2DLib.make_ember_particles(Vector3(0.24, 0.16, 0.24), 24)
	embers.position = to_3d(MapData.OVERLOOK_FIRE_POS, fire_y + 0.32)
	root.add_child(embers)

	# Kestrel perched on SE overlook rock
	var kestrel_y := ground_y_at(MapData.KESTREL_ROCK_POS)
	var kestrel_spr := HD2DLib.make_sprite3d(
		assets_ref.get_tex("dragon_greyling_y5_0.png", "dragon_greyling_0.png"),
		"dragon_greyling_y5_0.png",
		0.054,
		true,
		0.0,
		true,
		true,
		0.34,
		0.22
	)
	kestrel_spr.position = to_3d(MapData.KESTREL_ROCK_POS, kestrel_y)
	kestrel_spr.visible = GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent
	root.add_child(kestrel_spr)
	handles["kestrel_spr"] = kestrel_spr

	# Subtle fireflies drifting across the woodland
	var fireflies := HD2DLib.make_firefly_particles(Vector3(24.0, 1.8, 16.0), 42)
	fireflies.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(fireflies)
