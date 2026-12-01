extends RefCounted

## Procedural 3D diorama builder for Bruges Coastal Outskirts (`outskirts`).
## Converts the 2400x1140 coastal fenland, Zwin feeder canal, arched stone
## causeway bridge, Flemish brick Tollhouse, wayside cairn shrine, and pine
## groves into an Octopath-style HD-2D twilight stealth diorama.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const TerraceBuilder := preload("res://scripts/hd2d/HD2DTerraceMeshBuilder.gd")
const FoliageScatter := preload("res://scripts/hd2d/HD2DFoliageScatter.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1200.0, 570.0)
const WATER_Y := -1.25
const UPPER_WEIR_WATER_Y := -0.36
const WEIR_Y := 342.0

const CANAL_RECT := Rect2(1152, 0, 96, 1140)
const BRIDGE_RECT := Rect2(1120, 496, 160, 96)
const TOLLHOUSE_RECT := Rect2(560, 260, 148, 124)
const SHRINE_RECT := Rect2(1540, 290, 96, 86)

const ROAD_RECTS: Array[Rect2] = [
	Rect2(0, 504, 1152, 112),
	Rect2(1248, 496, 620, 96),
	Rect2(1820, 464, 580, 112),
	Rect2(320, 560, 120, 580),
]

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_TURF := "res://assets/hd2d/textures/tex_turf_overhang.png"
const TEX_CLIFF_EARTH := "res://assets/hd2d/textures/tex_cliff_earth_fluted.png"
const TEX_CLIFF_ROCK := "res://assets/hd2d/textures/tex_cliff_rock_strata.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_HARBOR_COBBLE := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_CLAY_ROOF := "res://assets/hd2d/textures/tex_clay_roof.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"


## Deterministic 1-2 tier coastal bluff elevation (+1.4m / +2.8m) on non-walkable N/S fringes.
static func bluff_height_at(p2d: Vector2) -> float:
	# Keep canal corridor & bridge completely clear
	if p2d.x >= 1118.0 and p2d.x <= 1282.0:
		return 0.0
	# Keep SW Port Towpath + South Fork Watcher patrol lane clear
	if p2d.y > 760.0 and p2d.x >= 225.0 and p2d.x <= 535.0:
		return 0.0
	var wave_n: float = sin(p2d.x * 0.0085) * 24.0 + cos(p2d.x * 0.019 + 0.6) * 14.0
	# Tuck slightly northward behind Tollhouse so cottage yard breathes cleanly
	var toll_recess: float = 52.0 if (p2d.x >= 520.0 and p2d.x <= 740.0) else 0.0
	var n_t1_y: float = 196.0 + wave_n - toll_recess
	var n_t2_y: float = 96.0 + wave_n * 0.65 - toll_recess * 0.45
	if p2d.y < n_t2_y:
		return 2.8
	if p2d.y < n_t1_y:
		return 1.4

	var wave_s: float = sin(p2d.x * 0.0078 + 1.2) * 22.0 + cos(p2d.x * 0.017) * 12.0
	var s_t1_y: float = 924.0 + wave_s
	var s_t2_y: float = 1032.0 + wave_s * 0.6
	if p2d.y > s_t2_y:
		return 2.8
	if p2d.y > s_t1_y:
		return 1.4
	return 0.0


static func ground_y_at(p2d: Vector2) -> float:
	if BRIDGE_RECT.has_point(p2d):
		return 0.08
	var bh: float = bluff_height_at(p2d)
	if bh > 0.01:
		return bh
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = bool(root.get_meta("open_world_chunk", false))
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.09, 0.14, 0.28),
			Color(0.32, 0.35, 0.46),
			Color(0.20, 0.24, 0.34),
			0.76,
			Color(0.86, 0.88, 0.98),
			0.0032
		)

	_build_terrain_and_canal(root, region_ref, is_ow)
	_build_coastal_bluffs(root)
	_build_bridge_and_roads(root)
	_build_tollhouse_and_shrine(root, assets_ref, handles)
	_build_props_and_foliage(root, region_ref, assets_ref, handles)
	_build_octopath_foliage(root, region_ref)
	return handles


static func _add_ground_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material(region_ref) -> ShaderMaterial:
	var splat_rect := Rect2(-120.0, -120.0, 2640.0, 1380.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 160)

	# Ch 1 (G): Organic coastal turf mottling + pine stand needles
	sc.paint_mottle(1, 0.66, 0.0055, 0.47, 521)
	if region_ref != null:
		for tp in region_ref.PINE_POSITIONS:
			sc.paint_circle(Vector2(tp), 50.0, 1, 0.86, 54.0)

	# Ch 0 (R): Dirt causeway roads + worn patches around roadside cover props
	for rd: Rect2 in ROAD_RECTS:
		sc.paint_rect(rd, 0, 1.0, 68.0, 38.0)
	if region_ref != null:
		for cs in region_ref.COVER_SPECS:
			sc.paint_circle(Rect2(cs["rect"]).get_center(), 40.0, 0, 0.60, 48.0)

	# Ch 2 (B): West gate cobble, Tollhouse apron, and canal bridge approaches framed in dirt
	var cobble_rects: Array = [
		Rect2(0, 504, 380, 112),
		Rect2(TOLLHOUSE_RECT.position.x - 16.0, TOLLHOUSE_RECT.end.y - 4.0, TOLLHOUSE_RECT.size.x + 32.0, 46.0),
		Rect2(1072, 496, 80, 96),
		Rect2(1248, 496, 80, 96),
	]
	for cr: Rect2 in cobble_rects:
		sc.paint_rect(cr.grow(26.0), 0, 0.68, 56.0, 34.0)
		sc.erase_rect(cr.grow(-10.0), 0, 32.0, 22.0)
		sc.paint_rect(cr, 2, 1.0, 44.0, 28.0)

	# Ch 3 (A): Wayside Cairn clearing + stony canal bank verges
	sc.paint_rect(SHRINE_RECT.grow(42.0), 0, 0.68, 56.0, 34.0)
	sc.paint_rect(SHRINE_RECT.grow(18.0), 3, 0.96, 54.0, 34.0)
	sc.paint_rect(Rect2(1134, -120, 22, 1380), 3, 0.72, 44.0, 10.0)
	sc.paint_rect(Rect2(1244, -120, 22, 1380), 3, 0.72, 44.0, 10.0)

	sc.erase_rect(CANAL_RECT, 0, 20.0, 6.0)
	sc.erase_rect(CANAL_RECT, 2, 20.0, 6.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_FLEMISH_COBBLE,
		"tex_a": TEX_STONE,
		"tint_base": Color(0.88, 0.94, 0.84),
		"tint_r": Color(0.95, 0.90, 0.84),
		"tint_g": Color(0.86, 0.92, 0.82),
		"tint_b": Color(0.96, 0.95, 0.92),
		"tint_a": Color(0.84, 0.86, 0.88),
		"uv_base": 0.50,
		"uv_r": 0.58,
		"uv_g": 0.46,
		"uv_b": 0.63,
		"uv_a": 0.68,
		"side_layer": 4,
		"wet_layer": 0,
		"wobble_world_m": 1.35,
		"edge_noise_amp": 0.38,
		"blend_sharpness": 0.54,
		"fusion_softness": 0.64,
		"seam_tint_amp": 0.16,
		"dist_anti_moire": 0.74,
		"macro_var_amp": 0.16,
	})


static func _build_terrain_and_canal(root: Node3D, region_ref, is_ow: bool = false) -> void:
	# Sunken Zwin feeder canal peat bed + stepped weir waterfall water channel (WATER_Y = -1.25m)
	var canal_y0: float = 0.0 if is_ow else -1100.0
	var canal_h: float = 1140.0 if is_ow else 3400.0
	_add_ground_slab(root, Rect2(1140, canal_y0, 120, canal_h), -1.85, 0.40, TEX_PEAT, 0.48, Color(0.32, 0.36, 0.40))

	# Upper weir pool north of WEIR_Y (y = canal_y0 .. WEIR_Y) at UPPER_WEIR_WATER_Y (-0.36m)
	var upper_h: float = maxf(24.0, WEIR_Y - canal_y0)
	_add_ground_slab(root, Rect2(1144, canal_y0, 112, upper_h), -0.92, 0.50, TEX_CLIFF_ROCK, 0.56, Color(0.60, 0.62, 0.60))
	var upper_water := HD2DLib.make_water_plane(
		Vector2(108.0 / PX_PER_M, upper_h / PX_PER_M),
		Color(0.05, 0.15, 0.24),
		Color(0.14, 0.30, 0.42),
		Color(0.40, 0.62, 0.72)
	)
	upper_water.position = to_3d(Vector2(1200.0, canal_y0 + upper_h * 0.5), UPPER_WEIR_WATER_Y)
	root.add_child(upper_water)

	# Stone weir crest lip & animated white-foam waterfall curtain north of the arched stone bridge
	var weir_lip := HD2DLib.make_textured_box(Vector3(106.0 / PX_PER_M, 0.92, 0.38), TEX_CLIFF_ROCK, 0.74, 0.90, Color(0.82, 0.84, 0.80))
	weir_lip.position = to_3d(Vector2(1200.0, WEIR_Y - 5.0), UPPER_WEIR_WATER_Y - 0.50)
	root.add_child(weir_lip)
	TerraceBuilder.build_waterfall_curtain_3d(
		root,
		Vector2(1154.0, WEIR_Y + 3.0),
		Vector2(1246.0, WEIR_Y + 3.0),
		UPPER_WEIR_WATER_Y + 0.02,
		WATER_Y,
		func(p2d: Vector2, y: float = 0.0) -> Vector3: return to_3d(p2d, y)
	)

	# Lower sunken Zwin canal water plane (y = WEIR_Y .. canal_y0 + canal_h) at WATER_Y (-1.25m)
	var lower_h: float = maxf(40.0, (canal_y0 + canal_h) - WEIR_Y)
	var water := HD2DLib.make_water_plane(
		Vector2(112.0 / PX_PER_M, lower_h / PX_PER_M),
		Color(0.04, 0.12, 0.20),
		Color(0.12, 0.26, 0.38),
		Color(0.34, 0.56, 0.66)
	)
	water.position = to_3d(Vector2(1200.0, WEIR_Y + lower_h * 0.5), WATER_Y)
	root.add_child(water)

	# Splat-blended Flanders coastal fenland turf (clamped to [0..2400, 0..1140] when open_world_chunk)
	var splat_mat := _build_splat_material(region_ref)
	if is_ow:
		_add_ground_slab(root, Rect2(0, 0, 1152, 1140), 0.0, 2.05, TEX_MOSS, 0.50, Color(0.88, 0.94, 0.84)).material_override = splat_mat
		_add_ground_slab(root, Rect2(1248, 0, 1152, 1140), 0.0, 2.05, TEX_MOSS, 0.50, Color(0.88, 0.94, 0.84)).material_override = splat_mat
	else:
		_add_ground_slab(root, Rect2(-1400, -1100, 2552, 3400), 0.0, 2.05, TEX_MOSS, 0.50, Color(0.88, 0.94, 0.84)).material_override = splat_mat
		_add_ground_slab(root, Rect2(1248, -1100, 2552, 3400), 0.0, 2.05, TEX_MOSS, 0.50, Color(0.88, 0.94, 0.84)).material_override = splat_mat

	# Stepped rocky limestone strata canal ledges + overhanging mossy turf lips along West & East banks
	for side_i in range(2):
		var is_west: bool = side_i == 0
		var lip_x: float = 1144.0 if is_west else 1244.0
		var ledge_x: float = 1150.0 if is_west else 1236.0
		for seg: Array in [[canal_y0, 496.0 - canal_y0], [592.0, (canal_y0 + canal_h) - 592.0]]:
			var sy: float = float(seg[0])
			var sh: float = float(seg[1])
			# Deep rocky strata wall down into the sunken -1.25m canal gorge
			_add_ground_slab(root, Rect2(lip_x, sy, 14, sh), -0.04, 1.85, TEX_CLIFF_ROCK, 0.72, Color(0.86, 0.88, 0.84))
			# Mid-gorge stepped rocky shelf at -0.62m
			_add_ground_slab(root, Rect2(ledge_x, sy, 12, sh), -0.62, 1.25, TEX_CLIFF_ROCK, 0.76, Color(0.76, 0.80, 0.76))
			# Protruding dark mossy turf overhang lip crowning the bank
			_add_ground_slab(root, Rect2(lip_x - (2.0 if is_west else 4.0), sy, 20, sh), 0.032, 0.14, TEX_TURF, 0.68, Color(0.90, 0.96, 0.84))

	# 3D treeline perimeter ridges (auto-skipped when open_world_chunk)
	HD2DLib.build_horizon_treeline_3d(root, 38.0, 34.0, Color(0.11, 0.16, 0.18))


static func _build_coastal_bluffs(root: Node3D) -> void:
	# Multi-tier (+1.4m / +2.8m) Octopath fluted earth/rock coastal bluffs framing N & S fringes
	var bluff_h_fn := func(p2d: Vector2) -> float:
		var bh: float = bluff_height_at(p2d)
		# Drop flat cells -0.10m below splat ground so cliffs & turf lips emit cleanly with zero Z-fighting
		return bh if bh > 0.05 else -0.10
	var bluff_col_fn := func(p2d: Vector2, h: float) -> Color:
		if h >= 2.4:
			return Color(0.80, 0.88, 0.76, 1.0)
		return Color(0.88, 0.95, 0.84, 1.0)
	var zero_ramp := func(_p2d: Vector2) -> bool:
		return false

	# North coastal bluff strip (y = 0..256)
	TerraceBuilder.build_stepped_terrace_chunk(
		root,
		Rect2(0.0, 0.0, 2400.0, 256.0),
		48.0,
		bluff_h_fn,
		func(p2d: Vector2, y: float = 0.0) -> Vector3: return to_3d(p2d, y),
		{
			"name_prefix": "OutskirtsNorthBluff",
			"use_rock_cliffs": false,
			"is_ramp_fn": zero_ramp,
			"color_fn": bluff_col_fn,
			"uv_scale": 0.48,
			"lip_outset_m": 0.20,
			"lip_skirt_m": 0.26,
			"cliff_jitter_m": 0.14,
		}
	)
	# South coastal bluff strip (y = 864..1140)
	TerraceBuilder.build_stepped_terrace_chunk(
		root,
		Rect2(0.0, 864.0, 2400.0, 276.0),
		48.0,
		bluff_h_fn,
		func(p2d: Vector2, y: float = 0.0) -> Vector3: return to_3d(p2d, y),
		{
			"name_prefix": "OutskirtsSouthBluff",
			"use_rock_cliffs": false,
			"is_ramp_fn": zero_ramp,
			"color_fn": bluff_col_fn,
			"uv_scale": 0.48,
			"lip_outset_m": 0.20,
			"lip_skirt_m": 0.26,
			"cliff_jitter_m": 0.14,
		}
	)


static func _build_bridge_and_roads(root: Node3D) -> void:
	# 3D stone arched causeway bridge across Zwin feeder canal (deck at y = 0.08)
	_add_ground_slab(root, BRIDGE_RECT, 0.08, 0.24, TEX_HARBOR_COBBLE, 0.68, Color(0.94, 0.94, 0.96))
	# Arched stone piers planted solidly into the -1.85m gorge bed
	for px: float in [1136.0, 1244.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.46, 1.95, BRIDGE_RECT.size.y / PX_PER_M + 0.18), TEX_STONE, 0.72, 0.90)
		pier.position = to_3d(Vector2(px + 10.0, BRIDGE_RECT.get_center().y), -0.92)
		root.add_child(pier)
	# Bridge parapet stone curbs along North & South edges
	for py: float in [BRIDGE_RECT.position.y + 5.0, BRIDGE_RECT.end.y - 5.0]:
		var parapet := HD2DLib.make_textured_box(Vector3(BRIDGE_RECT.size.x / PX_PER_M, 0.34, 0.22), TEX_STONE, 0.78, 0.90)
		parapet.position = to_3d(Vector2(BRIDGE_RECT.get_center().x, py), 0.25)
		root.add_child(parapet)


static func _add_glowing_window(parent: Node3D, wall_pos: Vector3, win_sz: Vector2, emit_col: Color) -> void:
	# Dark timber frame -> Glowing glass pane -> Non-overlapping cross mullions
	var frame := HD2DLib.make_color_box(Vector3(win_sz.x + 0.14, win_sz.y + 0.14, 0.04), Color(0.18, 0.12, 0.08), 0.86)
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.020)
	parent.add_child(frame)

	var glass := HD2DLib.make_color_box(Vector3(win_sz.x, win_sz.y, 0.028), emit_col.darkened(0.25), 0.28, emit_col, 1.9, 0.05)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.056)
	parent.add_child(glass)

	var v_bar := HD2DLib.make_color_box(Vector3(0.05, win_sz.y + 0.04, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	v_bar.position = wall_pos + Vector3(0.0, 0.0, 0.082)
	parent.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.04, 0.05, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	h_bar.position = wall_pos + Vector3(0.0, 0.0, 0.106)
	parent.add_child(h_bar)


static func _build_tollhouse_and_shrine(root: Node3D, assets_ref, handles: Dictionary) -> void:
	# Flemish brick + plaster Tollhouse cottage trimmed to its exact 2D collider
	var th_rect := Rect2(568, 302, 132, 82)
	var b := BuildingComposer.build(
		root,
		to_3d(th_rect.get_center(), 0.0),
		th_rect.size.x / PX_PER_M,
		2.15,
		1.30,
		th_rect.size.y / PX_PER_M,
		"building_house.png",
		TEX_PLASTER,
		TEX_CLAY_ROOF,
		true,
		Color(0.98, 0.72, 0.30)
	)
	b.name = "TollhouseCottage"
	var smk := HD2DLib.make_smoke_particles(Vector3(0.20, 0.12, 0.20), 16)
	smk.position = Vector3((th_rect.size.x / PX_PER_M) * 0.28, 3.65, -(th_rect.size.y / PX_PER_M) * 0.18)
	b.add_child(smk)

	handles["tollhouse_glow_pos"] = to_3d(Vector2(TOLLHOUSE_RECT.get_center().x, TOLLHOUSE_RECT.end.y + 12.0), 1.35)

	# Wayside Stone Cairn shrine
	var shrine_base := HD2DLib.make_textured_box(Vector3(1.55, 0.28, 1.35), TEX_STONE, 0.80, 0.92)
	shrine_base.position = to_3d(SHRINE_RECT.get_center(), 0.14)
	root.add_child(shrine_base)
	if assets_ref != null:
		var cairn_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_cairn_stone.png"), "prop_cairn_stone.png", 0.056)
		cairn_spr.position = to_3d(SHRINE_RECT.get_center(), 0.28)
		root.add_child(cairn_spr)

	# West Gate stone piers at (8, 480) & (8, 600)
	for py: float in [480.0, 600.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.68, 2.35, 0.68), TEX_STONE, 0.78, 0.90)
		pier.position = to_3d(Vector2(14.0, py), 1.175)
		root.add_child(pier)
		var cap := HD2DLib.make_textured_box(Vector3(0.82, 0.34, 0.82), TEX_SLATE_ROOF, 0.80, 0.86)
		cap.position = to_3d(Vector2(14.0, py), 2.52)
		root.add_child(cap)


static func _build_props_and_foliage(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if assets_ref == null:
		handles["lantern_specs"] = []
		return

	# 22 cover props
	var cover_specs: Array = region_ref.COVER_SPECS if region_ref != null else []
	for cs in cover_specs:
		var cr: Rect2 = cs["rect"]
		var tname: String = str(cs["tex"])
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, 0.050)
		var cpos: Vector2 = cr.get_center()
		pspr.position = to_3d(cpos, ground_y_at(cpos))
		root.add_child(pspr)

	# Pine trees are now emitted as layered 3D Octopath pines/oaks in _build_octopath_foliage()

	# 3 milestones
	for mp: Vector2 in [Vector2(152, 492), Vector2(458, 636), Vector2(2180, 456)]:
		var ms := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_milestone.png"), "prop_milestone.png", 0.052)
		ms.position = to_3d(mp, ground_y_at(mp))
		root.add_child(ms)

	# 6 lantern posts -> bulb visuals + candidate specs for 6-slot light pooler (NO static OmniLight3Ds)
	var lantern_pts: Array = region_ref.lanterns if region_ref != null else [
		Vector2(136, 492), Vector2(714, 370), Vector2(1118, 488),
		Vector2(1282, 598), Vector2(1588, 378), Vector2(2220, 456),
	]
	var lspecs: Array = []
	for li in range(lantern_pts.size()):
		var lp := Vector2(lantern_pts[li])
		var gy_l := ground_y_at(lp)
		var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_lantern.png"), "prop_lantern.png", 0.048, true, 0.22)
		lspr.position = to_3d(lp, gy_l)
		root.add_child(lspr)
		var flame_y := gy_l + 17.0 * 0.048
		var bulb := HD2DLib.make_soft_glow_halo(to_3d(lp, flame_y), 0.44, Color(1.0, 0.76, 0.34), 0.28)
		root.add_child(bulb)
		lspecs.append({
			"pos": to_3d(lp, flame_y + 0.06),
			"bulb": bulb,
			"color": Color(1.0, 0.78, 0.38),
			"energy": 2.65,
			"range": 9.2,
			"attenuation": 1.50,
			"flicker_phase": float(li) * 1.15,
			"flicker_amp": 0.07,
		})
	handles["lantern_specs"] = lspecs


static func _is_outskirts_clear_for_flora(p2d: Vector2, cover_specs: Array) -> bool:
	if p2d.x < 16.0 or p2d.x > 2384.0 or p2d.y < 16.0 or p2d.y > 1124.0:
		return false
	if CANAL_RECT.grow(14.0).has_point(p2d):
		return false
	if BRIDGE_RECT.grow(24.0).has_point(p2d):
		return false
	if TOLLHOUSE_RECT.grow(28.0).has_point(p2d):
		return false
	if SHRINE_RECT.grow(24.0).has_point(p2d):
		return false
	for rd: Rect2 in ROAD_RECTS:
		if rd.grow(18.0).has_point(p2d):
			return false
	# Keep warden patrol corridors & cover prop footprints clear
	for cs in cover_specs:
		if Rect2(cs["rect"]).grow(14.0).has_point(p2d):
			return false
	return true


static func _build_octopath_foliage(root: Node3D, region_ref) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41092
	var cover_specs: Array = region_ref.COVER_SPECS if region_ref != null else []
	var pine_positions: Array = region_ref.PINE_POSITIONS if region_ref != null else []

	# 1. Layered 3D Octopath Pines & Oaks (existing 40 PINE_POSITIONS + dense bluff-top groves)
	var tree_placements: Array[Dictionary] = []
	for idx in range(pine_positions.size()):
		var p2 := Vector2(pine_positions[idx])
		var gy: float = ground_y_at(p2)
		var is_oak: bool = (idx % 5 == 2) and gy < 0.5
		tree_placements.append({
			"kind": "oak" if is_oak else "pine",
			"pos": to_3d(p2, gy),
			"scale": rng.randf_range(0.92, 1.24),
			"yaw": rng.randf_range(0.0, TAU),
			"tint": Color(0.84, 0.94, 0.80) if is_oak else Color(0.76, 0.88, 0.80),
		})
	# Extra bluff-top pines framing the northern & southern coastal ridges
	for bx_i in range(32):
		var bx: float = 54.0 + float(bx_i) * 74.0 + rng.randf_range(-16.0, 16.0)
		if bx >= 1110.0 and bx <= 1290.0:
			continue
		for by_base: float in [58.0, 132.0, 995.0, 1082.0]:
			if by_base > 800.0 and bx >= 210.0 and bx <= 550.0:
				continue
			var bp := Vector2(bx, by_base + rng.randf_range(-14.0, 14.0))
			var bgy: float = bluff_height_at(bp)
			if bgy < 1.0:
				continue
			if rng.randf() > 0.52:
				continue
			tree_placements.append({
				"kind": "oak" if rng.randf() < 0.20 else "pine",
				"pos": to_3d(bp, bgy),
				"scale": rng.randf_range(0.95, 1.38),
				"yaw": rng.randf_range(0.0, TAU),
				"tint": Color(0.74, 0.88, 0.78),
			})
	FoliageScatter.build_octopath_trees_multimesh(root, tree_placements, "OutskirtsOctoTrees")

	# 2. Lush ground flora: grass tufts, wildflowers, ferns, bushes, riverbank reeds & hanging cliff fringes
	var flora_placements: Array[Dictionary] = []
	var fences: Array[Dictionary] = []
	var logs: Array[Dictionary] = []

	# Riverbank reeds & canal-edge hanging cliff fringes along both banks of the sunken Zwin canal
	for y_step in range(28, 1116, 26):
		var fy: float = float(y_step)
		if fy >= 484.0 and fy <= 606.0:
			continue
		var bank_water_y: float = UPPER_WEIR_WATER_Y if fy < WEIR_Y else WATER_Y
		for side in [-1.0, 1.0]:
			var bank_x: float = (1142.0 if side < 0.0 else 1258.0) + rng.randf_range(-5.0, 5.0)
			# Hanging grass fringe overhanging the rocky canal gorge lip
			flora_placements.append({
				"kind": "cliff_fringe",
				"pos": to_3d(Vector2(1152.0 if side < 0.0 else 1248.0, fy), 0.02),
				"scale": rng.randf_range(0.85, 1.12),
				"yaw": PI * 0.5 if side < 0.0 else -PI * 0.5,
				"tint": Color(0.86, 0.94, 0.82),
			})
			# Tall riverbank reeds standing along the lower rocky shelf & waterline
			if rng.randf() < 0.72:
				flora_placements.append({
					"kind": "reeds",
					"pos": to_3d(Vector2(1158.0 if side < 0.0 else 1242.0, fy + rng.randf_range(-8.0, 8.0)), bank_water_y + 0.06),
					"scale": rng.randf_range(0.85, 1.25),
					"yaw": rng.randf_range(0.0, TAU),
					"tint": Color(0.84, 0.92, 0.80),
				})
			# Bankside grass tufts & wildflowers just behind the lip
			if rng.randf() < 0.65:
				flora_placements.append({
					"kind": "flower" if rng.randf() < 0.28 else "grass",
					"pos": to_3d(Vector2(bank_x - side * 14.0, fy), 0.0),
					"scale": rng.randf_range(0.85, 1.18),
					"yaw": rng.randf_range(0.0, TAU),
					"tint": Color(0.88, 0.95, 0.82),
				})

	# Cliff-rim fringes & rustic wooden lookout fences along North & South coastal bluffs
	for fx_i in range(24, 2376, 36):
		var fx: float = float(fx_i)
		if fx >= 1110.0 and fx <= 1290.0:
			continue
		# Probe North bluff rim (y ~ 130..230)
		for ny in range(112, 232, 16):
			var h_hi: float = bluff_height_at(Vector2(fx, float(ny) - 10.0))
			var h_lo: float = bluff_height_at(Vector2(fx, float(ny) + 10.0))
			if h_hi - h_lo >= 1.0:
				flora_placements.append({
					"kind": "cliff_fringe",
					"pos": to_3d(Vector2(fx, float(ny)), h_hi + 0.02),
					"scale": rng.randf_range(0.92, 1.18),
					"yaw": 0.0,
					"tint": Color(0.88, 0.95, 0.84),
				})
				if (fx_i % 144) == 24 and rng.randf() < 0.65:
					fences.append({
						"pos": to_3d(Vector2(fx, float(ny) - 14.0), h_hi),
						"scale": 0.95,
						"length": 2.2,
						"yaw": 0.0,
						"tint": Color(0.90, 0.84, 0.74),
					})
				break
		# Probe South bluff rim (y ~ 890..960), avoiding SW towpath
		if fx < 220.0 or fx > 540.0:
			for sy in range(886, 972, 16):
				var sh_lo: float = bluff_height_at(Vector2(fx, float(sy) - 10.0))
				var sh_hi: float = bluff_height_at(Vector2(fx, float(sy) + 10.0))
				if sh_hi - sh_lo >= 1.0:
					flora_placements.append({
						"kind": "cliff_fringe",
						"pos": to_3d(Vector2(fx, float(sy)), sh_hi + 0.02),
						"scale": rng.randf_range(0.92, 1.18),
						"yaw": PI,
						"tint": Color(0.88, 0.95, 0.84),
					})
					break

	# Meadow & roadside verge grass tufts, wildflowers, ferns, bushes & fallen logs
	for gx in range(44, 2360, 58):
		for gy_i in range(44, 1100, 54):
			var p2 := Vector2(float(gx) + rng.randf_range(-20.0, 20.0), float(gy_i) + rng.randf_range(-18.0, 18.0))
			if not _is_outskirts_clear_for_flora(p2, cover_specs):
				continue
			var r_roll: float = rng.randf()
			if r_roll > 0.68:
				continue
			var h_y: float = ground_y_at(p2)
			var kind := "grass"
			if r_roll < 0.10:
				kind = "bush"
			elif r_roll < 0.24:
				kind = "fern"
			elif r_roll < 0.40:
				kind = "flower"
			flora_placements.append({
				"kind": kind,
				"pos": to_3d(p2, h_y),
				"scale": rng.randf_range(0.82, 1.24),
				"yaw": rng.randf_range(0.0, TAU),
				"tint": Color(rng.randf_range(0.84, 0.98), rng.randf_range(0.90, 1.02), rng.randf_range(0.78, 0.92)),
			})
			# Occasional mossy fallen log in off-road clearings
			if h_y < 0.2 and r_roll < 0.025 and (p2.y < 370.0 or p2.y > 700.0):
				logs.append({
					"pos": to_3d(p2, 0.0),
					"scale": rng.randf_range(0.85, 1.15),
					"length": rng.randf_range(1.9, 2.8),
					"yaw": rng.randf_range(0.0, TAU),
					"tint": Color(0.82, 0.86, 0.76),
				})

	FoliageScatter.build_grass_and_flora_multimeshes(root, flora_placements, "OutskirtsFlora")
	FoliageScatter.build_rustic_dressing_multimesh(root, fences, logs, [], "OutskirtsDressing")
