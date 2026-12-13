extends RefCounted

## Procedural HD-2D 3D diorama builder for Meuse Toll-Bridge & Noble Crossroads (`meuse_crossroads`, 2400x1600).
## Builds splat-blended meadow/highroad/cobble terrain, animated Meuse River plane,
## arched stone Toll-Bridge with twin slate-roofed gatehouses & toll-beam,
## The Gilded Boar Inn, Crossroads Smithy with glowing forge & anvil, village cottages,
## Lord Van Dalen's Stone Manor & Hayloft Barn, fenced pastures, 24 3D clustered trees,
## Namur stone milestone, and 10 dynamic lantern specs.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const TerraceBuilder := preload("res://scripts/hd2d/HD2DTerraceMeshBuilder.gd")
const FoliageScatter := preload("res://scripts/hd2d/HD2DFoliageScatter.gd")
const MapData := preload("res://scripts/regions/MeuseCrossroadsMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1200.0, 800.0)
const WATER_Y := -1.35
const UPPER_WATER_Y := -0.35
const WATERFALL_Y_2D := 320.0
const BRIDGE_DECK_Y := 0.18
const MANOR_TERRACE_Y := 1.40

const MANOR_TERRACE_RECT := Rect2(1420.0, 0.0, 980.0, 576.0)
const MANOR_STAIR_RECT := Rect2(1814.0, 576.0, 100.0, 124.0)
const BARN_STAIR_RECT := Rect2(2046.0, 576.0, 76.0, 118.0)

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_FLAGSTONE := "res://assets/hd2d/textures/tex_cobble_flagstone.png"
const TEX_LIMESTONE := "res://assets/hd2d/textures/tex_limestone_ashlar.png"
const TEX_SHINGLES := "res://assets/hd2d/textures/tex_wood_shingles.png"
const TEX_IRON := "res://assets/hd2d/textures/tex_wrought_iron.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_woven_canvas.png"
const TEX_SPEKLAGEN := "res://assets/hd2d/textures/tex_louvain_speklagen.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_CLAY_ROOF := "res://assets/hd2d/textures/tex_clay_roof.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_THATCH := "res://assets/hd2d/textures/tex_straw_thatch.png"
const TEX_BARK := "res://assets/hd2d/textures/tex_tree_bark.png"
const TEX_CANOPY := "res://assets/hd2d/textures/tex_leaf_canopy.png"


static func ground_y_at(p2d: Vector2) -> float:
	if MANOR_TERRACE_RECT.has_point(p2d):
		return MANOR_TERRACE_Y
	if MANOR_STAIR_RECT.has_point(p2d):
		var t: float = clampf((MANOR_STAIR_RECT.end.y - p2d.y) / maxf(1.0, MANOR_STAIR_RECT.size.y), 0.0, 1.0)
		return lerpf(0.0, MANOR_TERRACE_Y, t)
	if BARN_STAIR_RECT.has_point(p2d):
		var t2: float = clampf((BARN_STAIR_RECT.end.y - p2d.y) / maxf(1.0, BARN_STAIR_RECT.size.y), 0.0, 1.0)
		return lerpf(0.0, MANOR_TERRACE_Y, t2)
	if MapData.BRIDGE_RECT.has_point(p2d):
		return BRIDGE_DECK_Y
	for wr: Rect2 in MapData.MEUSE_WATER_RECTS:
		if wr.has_point(p2d):
			return UPPER_WATER_Y if p2d.y < WATERFALL_Y_2D else WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y_h: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y_h, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(world_3d: Node3D, _region, _assets) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = world_3d.get_meta("open_world_chunk", false)
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			world_3d,
			Color(0.24, 0.38, 0.62),
			Color(0.68, 0.72, 0.78),
			Color(0.52, 0.56, 0.62),
			1.12,
			Color(1.0, 0.94, 0.82),
			0.0024
		)
	else:
		handles["env_pack"] = {}

	_build_terrain_and_river(world_3d, handles, is_ow)
	_build_stone_toll_bridge(world_3d)
	_build_buildings(world_3d, handles)
	_build_pastures_and_props(world_3d)
	_build_trees_and_milestone(world_3d)
	_build_lanterns(world_3d, handles)
	return handles


static func _add_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = maxf(0.06, rect.size.x / PX_PER_M)
	var d: float = maxf(0.06, rect.size.y / PX_PER_M)
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.89, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material() -> ShaderMaterial:
	var splat_rect := Rect2(-160.0, -160.0, 2720.0, 1920.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 192)

	# Ch 1 (G): Woodland verge mottling & soft grazing patches
	sc.paint_mottle(1, 0.62, 0.0052, 0.46, 511)
	for tp: Vector2 in MapData.get_tree_positions():
		sc.paint_circle(tp, 58.0, 1, 0.86, 56.0)

	# Ch 0 (R): King's Highroad & village/manor spurs
	for rd: Rect2 in MapData.ROAD_SEGMENTS:
		sc.paint_rect(rd.grow(10.0), 0, 1.0, 44.0, 24.0)

	# Ch 2 (B): Muddy Meuse River banks
	sc.paint_rect(Rect2(1002.0, -160.0, 48.0, 1920.0), 2, 0.94, 48.0, 12.0)
	sc.paint_rect(Rect2(1290.0, -160.0, 48.0, 1920.0), 2, 0.94, 48.0, 12.0)
	sc.erase_rect(MapData.BRIDGE_RECT.grow(16.0), 2, 24.0, 10.0)

	# Ch 3 (A): Cobblestone aprons at Inn courtyard, Toll-Bridge approaches & Manor Terrace
	sc.paint_rect(Rect2(356.0, 550.0, 212.0, 102.0), 3, 0.94, 34.0, 18.0)
	sc.paint_rect(Rect2(920.0, 678.0, 124.0, 146.0), 3, 0.96, 32.0, 16.0)
	sc.paint_rect(Rect2(1296.0, 678.0, 124.0, 146.0), 3, 0.96, 32.0, 16.0)
	sc.paint_rect(Rect2(1720.0, 482.0, 276.0, 74.0), 3, 0.96, 32.0, 18.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_PINE,
		"tex_b": TEX_PEAT,
		"tex_a": TEX_COBBLE,
		"tint_base": Color(0.92, 0.98, 0.86),
		"tint_r": Color(0.96, 0.90, 0.80),
		"tint_g": Color(0.84, 0.92, 0.78),
		"tint_b": Color(0.56, 0.50, 0.42),
		"tint_a": Color(0.96, 0.94, 0.90),
		"uv_base": 0.48,
		"uv_r": 0.56,
		"uv_g": 0.46,
		"uv_b": 0.56,
		"uv_a": 0.64,
		"side_layer": 3,
		"wet_layer": 2,
		"wobble_world_m": 1.35,
		"edge_noise_amp": 0.36,
		"blend_sharpness": 0.58,
		"fusion_softness": 0.66,
		"seam_tint_amp": 0.14,
		"dist_anti_moire": 0.70,
		"macro_var_amp": 0.14,
	})


static func _build_terrain_and_river(root: Node3D, handles: Dictionary, is_ow: bool = false) -> void:
	# Deepened sunken Meuse riverbed extending past horizon
	var bed_rect := Rect2(1018.0, 0.0, 304.0, 1600.0) if is_ow else Rect2(1018.0, -1400.0, 304.0, 4400.0)
	_add_slab(root, bed_rect, -2.15, 0.45, TEX_PEAT, 0.46, Color(0.28, 0.34, 0.38))

	# Upper Meuse river pool north of waterfall (y < 320, y_3d = -0.35m)
	var upper_y0: float = 0.0 if is_ow else -1350.0
	var upper_rect := Rect2(1038.0, upper_y0, 264.0, WATERFALL_Y_2D - upper_y0)
	var upper_water := HD2DLib.make_water_plane(
		Vector2(upper_rect.size.x / PX_PER_M, upper_rect.size.y / PX_PER_M),
		Color(0.08, 0.22, 0.32),
		Color(0.18, 0.40, 0.52),
		Color(0.58, 0.78, 0.86)
	)
	upper_water.position = to_3d(upper_rect.get_center(), UPPER_WATER_Y)
	root.add_child(upper_water)

	# Rocky weir ledge + animated white-foam waterfall curtain dropping into the lower Meuse gorge
	_add_slab(root, Rect2(1038.0, WATERFALL_Y_2D - 22.0, 264.0, 24.0), UPPER_WATER_Y - 0.08, 1.35, TEX_STONE, 0.68, Color(0.66, 0.68, 0.66))
	TerraceBuilder.build_waterfall_curtain_3d(
		root,
		Vector2(1042.0, WATERFALL_Y_2D),
		Vector2(1298.0, WATERFALL_Y_2D),
		UPPER_WATER_Y,
		WATER_Y,
		to_3d
	)

	# Lower sunken Meuse River Gorge plane at y = -1.35m spanning x = 1040..1300
	var lower_y1: float = 1600.0 if is_ow else 2950.0
	var river_rect := Rect2(1038.0, WATERFALL_Y_2D, 264.0, lower_y1 - WATERFALL_Y_2D)
	var water := HD2DLib.make_water_plane(
		Vector2(river_rect.size.x / PX_PER_M, river_rect.size.y / PX_PER_M),
		Color(0.05, 0.16, 0.26),
		Color(0.15, 0.34, 0.46),
		Color(0.52, 0.74, 0.82)
	)
	water.position = to_3d(river_rect.get_center(), WATER_Y)
	root.add_child(water)
	handles["water_mesh"] = water

	# Splat-blended West & East meadow banks (0.0m village tier, clamped in open-world chunk mode)
	var splat_mat := _build_splat_material()
	var west_rect := Rect2(0.0, 0.0, 1040.0, 1600.0) if is_ow else Rect2(-1300.0, -1300.0, 2340.0, 4200.0)
	var east_rect := Rect2(1300.0, 0.0, 1100.0, 1600.0) if is_ow else Rect2(1300.0, -1300.0, 2400.0, 4200.0)
	var west_bank := _add_slab(root, west_rect, 0.0, 2.35, TEX_MOSS, 0.48, Color(0.92, 0.98, 0.86))
	west_bank.material_override = splat_mat
	var east_bank := _add_slab(root, east_rect, 0.0, 2.35, TEX_MOSS, 0.48, Color(0.92, 0.98, 0.86))
	east_bank.material_override = splat_mat

	# Stepped rocky stone-strata Meuse River Gorge banks (0.0m -> -0.72m shelf -> -1.75m channel)
	var gorge_height_fn := func(cp: Vector2) -> float:
		if cp.x < 1040.0 or cp.x > 1300.0:
			return -0.02
		if cp.x < 1072.0 or cp.x > 1268.0:
			return -0.72
		return -1.75
	TerraceBuilder.build_stepped_terrace_chunk(
		root,
		Rect2(1004.0, 0.0, 332.0, 1600.0),
		36.0,
		gorge_height_fn,
		to_3d,
		{
			"name_prefix": "MeuseGorge",
			"use_rock_cliffs": true,
			"cliff_threshold_m": 0.45,
			"skip_rect": MapData.BRIDGE_RECT.grow(10.0),
			"use_default_ramp_fn": false,
			"lip_outset_m": 0.16,
			"lip_skirt_m": 0.24,
			"cliff_jitter_m": 0.12,
			"color_fn": func(_cp: Vector2, h: float) -> Color:
				return Color(0.70, 0.80, 0.66) if h > -0.2 else Color(0.56, 0.60, 0.56),
		}
	)

	# Upper Noble Manor & Barn Terrace (+1.40m fluted earth cliff + overhanging dark turf lip)
	var manor_height_fn := func(cp: Vector2) -> float:
		if MANOR_TERRACE_RECT.has_point(cp):
			return MANOR_TERRACE_Y
		if MANOR_STAIR_RECT.has_point(cp):
			var t: float = clampf((MANOR_STAIR_RECT.end.y - cp.y) / maxf(1.0, MANOR_STAIR_RECT.size.y), 0.0, 1.0)
			return lerpf(-0.04, MANOR_TERRACE_Y, t)
		if BARN_STAIR_RECT.has_point(cp):
			var t2: float = clampf((BARN_STAIR_RECT.end.y - cp.y) / maxf(1.0, BARN_STAIR_RECT.size.y), 0.0, 1.0)
			return lerpf(-0.04, MANOR_TERRACE_Y, t2)
		return -0.04
	var manor_ramp_fn := func(cp: Vector2) -> bool:
		return MANOR_STAIR_RECT.grow(10.0).has_point(cp) or BARN_STAIR_RECT.grow(10.0).has_point(cp)
	TerraceBuilder.build_stepped_terrace_chunk(
		root,
		Rect2(1380.0, 0.0, 1020.0, 620.0),
		40.0,
		manor_height_fn,
		to_3d,
		{
			"name_prefix": "ManorTerrace",
			"use_rock_cliffs": false,
			"cliff_threshold_m": 0.55,
			"is_ramp_fn": manor_ramp_fn,
			"use_default_ramp_fn": false,
			"lip_outset_m": 0.18,
			"lip_skirt_m": 0.26,
			"cliff_jitter_m": 0.13,
			"color_fn": func(cp: Vector2, h: float) -> Color:
				if h < 0.5:
					return Color(0.76, 0.84, 0.68)
				var is_courtyard: bool = Rect2(1720.0, 482.0, 276.0, 86.0).has_point(cp)
				return Color(0.92, 0.90, 0.82) if is_courtyard else Color(0.74, 0.86, 0.64),
		}
	)

	# Carved Stone Staircase (Manor Avenue North) & Rustic Timber Retaining Steps (Barn Spur)
	TerraceBuilder.build_stone_staircase_3d(root, MANOR_STAIR_RECT, Vector2(0.0, -1.0), 0.0, MANOR_TERRACE_Y, to_3d, PX_PER_M)
	TerraceBuilder.build_timber_steps_3d(root, BARN_STAIR_RECT, Vector2(0.0, -1.0), 0.0, MANOR_TERRACE_Y, to_3d, PX_PER_M)

	# Dressed-limestone embankment quay walls flanking the river at bridge shoulders
	for qx: float in [1032.0, 1296.0]:
		_add_slab(root, Rect2(qx, 560.0, 12.0, 340.0), 0.06, 2.20, TEX_LIMESTONE, 0.72, Color(0.90, 0.88, 0.84))

	# Distant 3D valley treeline framing horizon
	HD2DLib.build_horizon_treeline_3d(root, 64.0, 52.0, Color(0.11, 0.18, 0.15))


static func _build_stone_toll_bridge(root: Node3D) -> void:
	var br: Rect2 = MapData.BRIDGE_RECT
	var stone_tint := Color(0.98, 0.95, 0.89)

	# Main arched flagstone bridge deck slab at y = 0.18 + gently sloped West/East cobblestone ramps
	_add_slab(root, br, BRIDGE_DECK_Y, 0.42, TEX_FLAGSTONE, 0.68, stone_tint)
	_add_slab(root, Rect2(br.position.x - 24.0, br.position.y + 12.0, 26.0, br.size.y - 24.0), 0.10, 0.24, TEX_COBBLE, 0.72, stone_tint)
	_add_slab(root, Rect2(br.end.x - 2.0, br.position.y + 12.0, 26.0, br.size.y - 24.0), 0.10, 0.24, TEX_COBBLE, 0.72, stone_tint)

	# 3 Dressed limestone cutwater bridge piers planted deep into the sunken Meuse riverbed + arch ribs
	for px: float in [1096.0, 1170.0, 1244.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.76, 2.35, (br.size.y + 22.0) / PX_PER_M), TEX_LIMESTONE, 0.70, 0.90, Color(0.84, 0.82, 0.78))
		pier.position = to_3d(Vector2(px, br.get_center().y), -1.02)
		root.add_child(pier)
		for sz_end: float in [br.position.y - 10.0, br.end.y + 10.0]:
			var nose := HD2DLib.make_textured_cylinder(0.26, 0.36, 2.32, TEX_LIMESTONE, 0.75, 0.90, Color(0.84, 0.82, 0.78))
			nose.position = to_3d(Vector2(px, sz_end), -1.00)
			root.add_child(nose)

	# Crenellated limestone parapets along North & South bridge rails
	for py: float in [br.position.y, br.end.y - 12.0]:
		_add_slab(root, Rect2(br.position.x + 6.0, py, br.size.x - 12.0, 12.0), BRIDGE_DECK_Y + 0.62, 0.62, TEX_LIMESTONE, 0.78, stone_tint)
		var mx: float = br.position.x + 24.0
		while mx <= br.end.x - 24.0:
			var merlon := HD2DLib.make_textured_box(Vector3(0.56, 0.24, 0.38), TEX_LIMESTONE, 0.82, 0.90, stone_tint)
			merlon.position = to_3d(Vector2(mx, py + 6.0), BRIDGE_DECK_Y + 0.74)
			root.add_child(merlon)
			mx += 48.0

	# Twin Limestone Toll-Bridge Gatehouses (toll_west & toll_east) with pointed slate roofs
	for gid: String in ["toll_west", "toll_east"]:
		var gr := Rect2(968.0, 558.0, 72.0, 110.0) if gid == "toll_west" else Rect2(1300.0, 558.0, 72.0, 110.0)
		var tw: float = gr.size.x / PX_PER_M
		var td: float = (gr.size.y * 0.76) / PX_PER_M
		var c3: Vector3 = to_3d(gr.get_center() + Vector2(0.0, 10.0), 0.0)
		var tower := HD2DLib.make_textured_box(Vector3(tw, 3.35, td), TEX_LIMESTONE, 0.68, 0.88, stone_tint)
		tower.position = c3 + Vector3(0.0, 1.675, 0.0)
		root.add_child(tower)
		var collar := HD2DLib.make_textured_box(Vector3(tw + 0.26, 0.34, td + 0.26), TEX_LIMESTONE, 0.78, 0.90, Color(0.92, 0.90, 0.86))
		collar.position = c3 + Vector3(0.0, 3.45, 0.0)
		root.add_child(collar)
		var spire := HD2DLib.make_textured_cylinder(0.10, maxf(tw, td) * 0.68, 1.75, TEX_SLATE_ROOF, 0.74, 0.84)
		spire.position = c3 + Vector3(0.0, 4.46, 0.0)
		root.add_child(spire)
		var slit := MeshInstance3D.new()
		slit.mesh = HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.28, 0.56, 0.06), 1.45)
		slit.material_override = BuildingComposer.get_dusk_window_mat(0 if gid == "toll_west" else 1)
		slit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slit.position = c3 + Vector3(0.0, 2.25, td * 0.5 + 0.02)
		root.add_child(slit)

	# Raised wooden counterweighted Toll-Beam on West approach (high clearance so wagons pass under!)
	var pivot_post := HD2DLib.make_textured_box(Vector3(0.22, 2.05, 0.22), TEX_TIMBER, 0.85, 0.88)
	pivot_post.position = to_3d(Vector2(1018.0, 682.0), 1.02)
	root.add_child(pivot_post)
	var beam := HD2DLib.make_textured_box(Vector3(0.16, 0.16, 3.40), TEX_OAK, 0.85, 0.84, Color(0.92, 0.78, 0.56))
	beam.position = to_3d(Vector2(1018.0, 742.0), 2.15)
	beam.rotation.x = -0.34
	root.add_child(beam)

	# Wrought-Iron Bridge Braziers flanking both approaches
	for bpos: Vector2 in [Vector2(1018.0, 672.0), Vector2(1322.0, 672.0)]:
		var stand := HD2DLib.make_textured_box(Vector3(0.28, 0.92, 0.28), TEX_IRON, 1.35, 0.52)
		stand.position = to_3d(bpos, 0.46)
		root.add_child(stand)
		var bowl := HD2DLib.make_textured_box(Vector3(0.46, 0.22, 0.46), TEX_IRON, 1.35, 0.48)
		bowl.position = to_3d(bpos, 0.96)
		root.add_child(bowl)
		var embers := HD2DLib.make_ember_particles(Vector3(0.16, 0.10, 0.16), 12)
		embers.position = to_3d(bpos, 1.18)
		root.add_child(embers)


static func _build_buildings(root: Node3D, handles: Dictionary) -> void:
	for b: Dictionary in MapData.get_buildings():
		var bid: String = String(b["id"])
		if bid == "toll_west" or bid == "toll_east":
			continue
		var r: Rect2 = b["rect"]
		var tname: String = String(b["tex"])
		var foot := Rect2(
			r.position.x + 10.0,
			r.position.y + r.size.y * 0.30,
			maxf(52.0, r.size.x - 20.0),
			maxf(48.0, r.size.y * 0.66)
		)
		var w: float = foot.size.x / PX_PER_M
		var d: float = foot.size.y / PX_PER_M

		match bid:
			"inn":
				var inn := BuildingComposer.build(root, to_3d(foot.get_center(), 0.0), w, 2.45, 1.40, d, tname, TEX_PLASTER, TEX_CLAY_ROOF, true, Color(1.0, 0.76, 0.34))
				# Wood-shingled porch overhang & support columns facing Inn Courtyard
				var porch_roof := HD2DLib.make_textured_box(Vector3(w * 0.84, 0.14, 1.05), TEX_SHINGLES, 0.86, 0.86, Color(0.90, 0.84, 0.76))
				porch_roof.position = Vector3(0.0, 1.56, d * 0.5 + 0.50)
				porch_roof.rotation.x = 0.22
				inn.add_child(porch_roof)
				for px_off: float in [-w * 0.36, -w * 0.12, w * 0.12, w * 0.36]:
					var col := HD2DLib.make_textured_box(Vector3(0.14, 1.48, 0.14), TEX_TIMBER, 0.85, 0.88)
					col.position = Vector3(px_off, 0.74, d * 0.5 + 0.90)
					inn.add_child(col)
				var inn_smoke := HD2DLib.make_smoke_particles(Vector3(0.16, 0.10, 0.16), 10)
				inn_smoke.position = Vector3(w * 0.28, 4.35, -d * 0.20)
				inn.add_child(inn_smoke)
				# Outdoor oak tavern tables & ale kegs in Inn Courtyard
				for tpos: Vector2 in [Vector2(388.0, 594.0), Vector2(528.0, 594.0)]:
					var top := HD2DLib.make_textured_box(Vector3(0.95, 0.09, 0.54), TEX_OAK, 0.90, 0.84)
					top.position = to_3d(tpos, 0.52)
					root.add_child(top)
					for lx: float in [-0.36, 0.36]:
						var leg := HD2DLib.make_textured_box(Vector3(0.10, 0.50, 0.44), TEX_TIMBER, 0.90, 0.88)
						leg.position = to_3d(tpos, 0.25) + Vector3(lx, 0.0, 0.0)
						root.add_child(leg)
				for kpos: Vector2 in [Vector2(364.0, 566.0), Vector2(552.0, 566.0)]:
					var keg := HD2DLib.make_textured_cylinder(0.22, 0.24, 0.54, TEX_OAK, 0.92, 0.84)
					keg.position = to_3d(kpos, 0.27)
					root.add_child(keg)

			"smithy":
				var sm := BuildingComposer.build(root, to_3d(foot.get_center(), 0.0), w, 2.15, 1.15, d, tname, TEX_STONE, TEX_SLATE_ROOF, false, Color(1.0, 0.58, 0.20))
				# Stone forge hearth chimney + smoke
				var chim := HD2DLib.make_textured_box(Vector3(0.86, 3.60, 0.86), TEX_BRICK, 0.76, 0.88)
				chim.position = Vector3(-w * 0.30, 1.80, -d * 0.28)
				sm.add_child(chim)
				var fsmoke := HD2DLib.make_smoke_particles(Vector3(0.18, 0.12, 0.18), 12)
				fsmoke.position = Vector3(-w * 0.30, 3.85, -d * 0.28)
				sm.add_child(fsmoke)
				# Open wood-shingled work awning facing North toward Highroad
				var awning := HD2DLib.make_textured_box(Vector3(w * 0.88, 0.14, 1.20), TEX_SHINGLES, 0.86, 0.88, Color(0.84, 0.78, 0.72))
				awning.position = Vector3(0.0, 1.68, -d * 0.5 - 0.55)
				awning.rotation.x = -0.18
				sm.add_child(awning)
				for apx: float in [-w * 0.38, w * 0.38]:
					var apost := HD2DLib.make_textured_box(Vector3(0.15, 1.62, 0.15), TEX_TIMBER, 0.85, 0.88)
					apost.position = Vector3(apx, 0.81, -d * 0.5 - 1.04)
					sm.add_child(apost)
				# Glowing orange forge hearth & heavy wrought-iron anvil on oak stump
				var forge_pos := Vector2(422.0, 914.0)
				var hearth_base := HD2DLib.make_textured_box(Vector3(0.92, 0.64, 0.72), TEX_LIMESTONE, 0.82, 0.90)
				hearth_base.position = to_3d(forge_pos, 0.32)
				root.add_child(hearth_base)
				var coal_glow := HD2DLib.make_glow_bulb(to_3d(forge_pos, 0.68), 0.24, Color(1.0, 0.44, 0.12), 2.8)
				coal_glow.scale = Vector3(1.5, 0.55, 1.1)
				root.add_child(coal_glow)
				handles["forge_glow"] = coal_glow
				var fembers := HD2DLib.make_ember_particles(Vector3(0.26, 0.12, 0.20), 16)
				fembers.position = to_3d(forge_pos, 0.82)
				root.add_child(fembers)
				var anvil_pos := Vector2(496.0, 914.0)
				var stump := HD2DLib.make_textured_cylinder(0.24, 0.28, 0.46, TEX_BARK, 0.88, 0.90)
				stump.position = to_3d(anvil_pos, 0.23)
				root.add_child(stump)
				var anvil := HD2DLib.make_textured_box(Vector3(0.56, 0.24, 0.26), TEX_IRON, 1.40, 0.46)
				anvil.position = to_3d(anvil_pos, 0.58)
				root.add_child(anvil)

			"manor":
				var manor_gy: float = ground_y_at(foot.get_center())
				var manor := BuildingComposer.build(root, to_3d(foot.get_center(), manor_gy), w, 2.95, 1.65, d, tname, TEX_SPEKLAGEN, TEX_SLATE_ROOF, false, Color(1.0, 0.82, 0.44))
				HD2DLib.add_landmark_turrets_and_buttresses(manor, Vector3(w, 2.95, d), TEX_LIMESTONE, TEX_SLATE_ROOF, 2, false)
				# Dressed-flagstone manor terrace & wide steps atop the +1.4m plateau
				_add_slab(root, Rect2(1740.0, 492.0, 232.0, 38.0), manor_gy + 0.14, 0.22, TEX_FLAGSTONE, 0.76, Color(0.95, 0.92, 0.87))
				_add_slab(root, Rect2(1816.0, 526.0, 80.0, 14.0), manor_gy + 0.07, 0.14, TEX_FLAGSTONE, 0.80, Color(0.92, 0.90, 0.85))

			"barn":
				var barn_gy: float = ground_y_at(foot.get_center())
				BuildingComposer.build(root, to_3d(foot.get_center(), barn_gy), w, 2.15, 1.32, d, tname, TEX_BRICK, TEX_THATCH, true, Color(0.96, 0.72, 0.34))

			_:
				var b_gy: float = ground_y_at(foot.get_center())
				BuildingComposer.build(root, to_3d(foot.get_center(), b_gy), w, 1.88, 1.06, d, tname, TEX_PLASTER, TEX_THATCH, true, Color(0.98, 0.74, 0.36))


static func _build_pastures_and_props(root: Node3D) -> void:
	# Merchant Willem's striped roadside stall near North Village Cottage
	var stall_pos := Vector2(734.0, 566.0)
	var counter := HD2DLib.make_textured_box(Vector3(1.55, 0.62, 0.58), TEX_OAK, 0.88, 0.86)
	counter.position = to_3d(stall_pos, 0.31)
	root.add_child(counter)
	for sx: float in [-0.70, 0.70]:
		var spost := HD2DLib.make_textured_box(Vector3(0.10, 1.52, 0.10), TEX_TIMBER, 0.90, 0.88)
		spost.position = to_3d(stall_pos, 0.76) + Vector3(sx, 0.0, -0.18)
		root.add_child(spost)
	var canopy_pivot := Node3D.new()
	canopy_pivot.position = to_3d(stall_pos, 1.56)
	canopy_pivot.add_to_group("hd2d_weather_awning")
	canopy_pivot.set_meta("kind", "stall")
	root.add_child(canopy_pivot)
	var canopy := HD2DLib.make_textured_box(Vector3(1.70, 0.09, 0.96), TEX_CANVAS, 1.15, 0.90, Color(0.76, 0.26, 0.22))
	canopy.rotation.x = 0.18
	canopy_pivot.add_child(canopy)
	var valance := HD2DLib.make_textured_box(Vector3(1.72, 0.12, 0.06), TEX_CANVAS, 1.20, 0.90, Color(0.92, 0.84, 0.68))
	valance.position = Vector3(0.0, -0.10, 0.46)
	canopy_pivot.add_child(valance)

	# Fenced Timber Pastures (respecting exact open gate gaps!) + water troughs + hay bales
	for p: Dictionary in MapData.get_pastures():
		var flist: Array = p["fences"]
		for fr_var in flist:
			if not (fr_var is Rect2):
				continue
			var fr: Rect2 = fr_var
			var horiz: bool = fr.size.x >= fr.size.y
			var seg_w: float = fr.size.x / PX_PER_M
			var seg_d: float = fr.size.y / PX_PER_M
			for ry: float in [0.34, 0.66]:
				var rail := HD2DLib.make_textured_box(
					Vector3(seg_w if horiz else 0.10, 0.09, 0.10 if horiz else seg_d),
					TEX_OAK, 0.90, 0.86
				)
				rail.position = to_3d(fr.get_center(), ry)
				root.add_child(rail)
			var span: float = fr.size.x if horiz else fr.size.y
			var post_cnt: int = maxi(2, int(round(span / 46.0)) + 1)
			for pi in range(post_cnt):
				var frac: float = float(pi) / float(maxi(1, post_cnt - 1))
				var ppos := Vector2(
					lerpf(fr.position.x + 4.0, fr.end.x - 4.0, frac) if horiz else fr.get_center().x,
					fr.get_center().y if horiz else lerpf(fr.position.y + 4.0, fr.end.y - 4.0, frac)
				)
				var post := HD2DLib.make_textured_box(Vector3(0.14, 0.86, 0.14), TEX_TIMBER, 0.88, 0.88)
				post.position = to_3d(ppos, 0.43)
				root.add_child(post)

		# Water trough & hay stack inside each pasture
		var tp := Vector2(p["trough_pos"])
		var trough := HD2DLib.make_textured_box(Vector3(1.12, 0.36, 0.48), TEX_OAK, 0.88, 0.86)
		trough.position = to_3d(tp, 0.18)
		root.add_child(trough)
		var twater := HD2DLib.make_color_box(Vector3(0.96, 0.06, 0.34), Color(0.16, 0.44, 0.60), 0.18)
		twater.position = to_3d(tp, 0.35)
		root.add_child(twater)
		var hay := HD2DLib.make_textured_box(Vector3(0.76, 0.48, 0.56), TEX_THATCH, 0.84, 0.94, Color(1.0, 0.94, 0.74))
		hay.position = to_3d(tp + Vector2(-46.0, 8.0), 0.24)
		root.add_child(hay)


static func _build_trees_and_milestone(root: Node3D) -> void:
	# 1. Octopath Layered Pixel-Art Pines & Oaks (canonical map trees + framing ridge groves)
	var tree_placements: Array[Dictionary] = []
	var trees: Array[Vector2] = MapData.get_tree_positions()
	for i in range(trees.size()):
		var tp: Vector2 = trees[i]
		var gy: float = ground_y_at(tp)
		var is_pine: bool = (tp.y < 360.0) or (i % 3 != 0)
		var sc: float = 0.92 + 0.28 * absf(sin(float(i) * 1.73))
		tree_placements.append({
			"pos": to_3d(tp, gy),
			"kind": "pine" if is_pine else "oak",
			"scale": sc,
			"yaw": fmod(float(i) * 2.17, TAU),
			"tint": Color(0.92, 0.98, 0.92) if is_pine else Color(1.02, 1.00, 0.90),
		})
	# Extra dramatic woodland backdrop trees along North Manor Ridge & outer valley fringes
	var extra_trees: Array[Vector2] = [
		Vector2(1460.0, 120.0), Vector2(1640.0, 110.0), Vector2(1860.0, 118.0), Vector2(2040.0, 128.0), Vector2(2240.0, 150.0),
		Vector2(2320.0, 260.0), Vector2(2320.0, 440.0), Vector2(1470.0, 340.0),
		Vector2(180.0, 140.0), Vector2(360.0, 140.0), Vector2(540.0, 150.0), Vector2(760.0, 150.0), Vector2(940.0, 170.0),
		Vector2(260.0, 1440.0), Vector2(520.0, 1460.0), Vector2(780.0, 1450.0), Vector2(1640.0, 1440.0), Vector2(2060.0, 1420.0),
	]
	for ei in range(extra_trees.size()):
		var etp: Vector2 = extra_trees[ei]
		var egy: float = ground_y_at(etp)
		var epine: bool = (ei % 4 != 0)
		tree_placements.append({
			"pos": to_3d(etp, egy),
			"kind": "pine" if epine else "oak",
			"scale": 0.98 + 0.34 * absf(cos(float(ei) * 1.41)),
			"yaw": fmod(float(ei) * 1.93, TAU),
			"tint": Color(0.88, 0.96, 0.90) if epine else Color(1.00, 1.00, 0.90),
		})
	FoliageScatter.build_octopath_trees_multimesh(root, tree_placements, "MeuseOctoTrees")

	# 2. Lush Terrace-Aware Ground Cover, Cliff-Lip Fringes, Riverbank Reeds & Overlook Fences
	var bldgs: Array[Dictionary] = MapData.get_buildings()
	var pastures: Array[Dictionary] = MapData.get_pastures()
	var is_road_fn := func(wx: float, wy: float) -> bool:
		var pt := Vector2(wx, wy)
		if MANOR_STAIR_RECT.grow(16.0).has_point(pt) or BARN_STAIR_RECT.grow(16.0).has_point(pt):
			return true
		if MapData.BRIDGE_RECT.grow(18.0).has_point(pt):
			return true
		for rd: Rect2 in MapData.ROAD_SEGMENTS:
			if rd.grow(14.0).has_point(pt):
				return true
		return false
	var is_water_fn := func(wx: float, wy: float) -> bool:
		var pt := Vector2(wx, wy)
		for wr: Rect2 in MapData.MEUSE_WATER_RECTS:
			if wr.has_point(pt):
				return true
		return false
	var is_excl_fn := func(wx: float, wy: float) -> bool:
		var pt := Vector2(wx, wy)
		if MapData.WEST_PORTAL_RECT.grow(40.0).has_point(pt):
			return true
		if Rect2(350.0, 545.0, 224.0, 112.0).has_point(pt): # Inn courtyard
			return true
		if Rect2(1716.0, 480.0, 286.0, 90.0).has_point(pt): # Manor stone courtyard
			return true
		for b: Dictionary in bldgs:
			if Rect2(b["rect"]).grow(14.0).has_point(pt):
				return true
		for p: Dictionary in pastures:
			if Rect2(p["rect"]).grow(8.0).has_point(pt):
				return true
		return false
	var h_fn := func(wx: float, wy: float) -> float:
		return ground_y_at(Vector2(wx, wy))
	var to3d_fn := func(wx: float, wy: float, h: float) -> Vector3:
		return to_3d(Vector2(wx, wy), h)

	FoliageScatter.scatter_along_terraces(
		root,
		Rect2(40.0, 40.0, 2320.0, 1520.0),
		64.0,
		h_fn,
		to3d_fn,
		{
			"name_prefix": "MeuseFoliage",
			"is_road_fn": is_road_fn,
			"is_water_fn": is_water_fn,
			"is_excluded_fn": is_excl_fn,
			"cliff_delta_m": 0.65,
			"probe_px": 42.0,
			"seed": 4219,
			"density": 1.15,
			"spawn_trees": false,
			"spawn_fences": false,
			"biome_tint": Color(0.98, 1.0, 0.94),
		}
	)

	# 3. Hand-placed Rustic Wooden Overlook Rail Fences framing the Manor Terrace cliff rim + logs
	var overlook_fences: Array[Dictionary] = []
	for fx: float in [1468.0, 1542.0, 1616.0, 1690.0, 1764.0, 1956.0, 2170.0, 2244.0, 2318.0]:
		overlook_fences.append({
			"pos": to_3d(Vector2(fx, MANOR_TERRACE_RECT.end.y - 10.0), MANOR_TERRACE_Y),
			"yaw": 0.0,
			"scale": 0.96,
			"length": 2.0,
			"tint": Color(0.94, 0.90, 0.84),
		})
	for fy: float in [140.0, 224.0, 308.0, 392.0, 476.0]:
		overlook_fences.append({
			"pos": to_3d(Vector2(MANOR_TERRACE_RECT.position.x + 12.0, fy), MANOR_TERRACE_Y),
			"yaw": PI * 0.5,
			"scale": 0.96,
			"length": 2.2,
			"tint": Color(0.94, 0.90, 0.84),
		})
	var rustic_logs: Array[Dictionary] = [
		{"pos": to_3d(Vector2(210.0, 440.0), 0.0), "yaw": 0.42, "scale": 1.0, "length": 2.4},
		{"pos": to_3d(Vector2(890.0, 1260.0), 0.0), "yaw": -0.65, "scale": 0.95, "length": 2.2},
		{"pos": to_3d(Vector2(1490.0, 1280.0), 0.0), "yaw": 0.28, "scale": 1.05, "length": 2.4},
		{"pos": to_3d(Vector2(2260.0, 460.0), MANOR_TERRACE_Y), "yaw": 1.12, "scale": 0.92, "length": 2.1},
	]
	FoliageScatter.build_rustic_dressing_multimesh(root, overlook_fences, rustic_logs, [], "MeuseOverlookDressing")

	# Carved Namur Highroad Limestone Milestone + directional timber signpost at (2280, 752)
	var mpos: Vector2 = MapData.NAMUR_SIGN_POS
	var mbase := HD2DLib.make_textured_box(Vector3(0.64, 0.28, 0.64), TEX_LIMESTONE, 0.82, 0.90)
	mbase.position = to_3d(mpos, 0.14)
	root.add_child(mbase)
	var obelisk := HD2DLib.make_textured_box(Vector3(0.40, 1.24, 0.36), TEX_LIMESTONE, 0.82, 0.88, Color(0.95, 0.93, 0.87))
	obelisk.position = to_3d(mpos, 0.84)
	root.add_child(obelisk)
	var arm := HD2DLib.make_textured_box(Vector3(0.92, 0.22, 0.08), TEX_OAK, 0.90, 0.86)
	arm.position = to_3d(mpos, 1.28) + Vector3(0.32, 0.0, 0.0)
	root.add_child(arm)


static func _build_lanterns(root: Node3D, handles: Dictionary) -> void:
	var lantern_specs: Array[Dictionary] = []
	var positions: Array[Vector2] = MapData.get_lantern_positions()
	for i in range(positions.size()):
		var lp: Vector2 = positions[i]
		var gy: float = ground_y_at(lp)
		var is_forge: bool = (i == 2)
		var post_h: float = 1.45 if is_forge else 2.05
		if not is_forge:
			var post := HD2DLib.make_textured_box(Vector3(0.13, post_h, 0.13), TEX_TIMBER, 0.88, 0.88)
			post.position = to_3d(lp, gy + post_h * 0.5)
			root.add_child(post)
			var cap := HD2DLib.make_textured_box(Vector3(0.28, 0.10, 0.28), TEX_IRON, 1.40, 0.54)
			cap.position = to_3d(lp, gy + post_h + 0.05)
			root.add_child(cap)
		var col: Color = Color(1.0, 0.56, 0.22) if is_forge else Color(1.0, 0.80, 0.40)
		var bulb_y: float = gy + (0.95 if is_forge else (post_h - 0.10))
		var bulb_pos3: Vector3 = to_3d(lp, bulb_y)
		var bulb := HD2DLib.make_glow_bulb(bulb_pos3, 0.14 if is_forge else 0.12, col, 2.4)
		root.add_child(bulb)
		lantern_specs.append({
			"pos2": lp,
			"pos3": bulb_pos3 + Vector3(0.0, 0.22, 0.0),
			"bulb": bulb,
			"color": col,
			"base_energy": 2.9 if is_forge else 2.2,
			"range": 9.8 if is_forge else 8.8,
			"flicker_phase": float(i) * 1.17,
			"always_on": is_forge,
		})
	handles["lantern_specs"] = lantern_specs
