extends RefCounted

## Procedural 3D diorama builder for Virelai Convoy Raid (`anna_ch1_raid`).
## Converts the 2400x1600 twilight Meuse/Brabant river canyon into an expansive
## Octopath-style HD-2D diorama with a sunken central animated river, steep
## pine-forested cliff banks, stone canyon walls, and distant horizon cards.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1200.0, 800.0)
const WATER_Y := -0.95
const FLIGHT_Y := 2.3

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"


static func ground_y_at(p2d: Vector2) -> float:
	if p2d.x >= 760.0 and p2d.x <= 1640.0:
		return WATER_Y
	if p2d.x < 420.0 or p2d.x > 1980.0:
		return 1.35
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func _add_ground_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.45, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func build_diorama(root: Node3D, _region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.09, 0.11, 0.24),
		Color(0.38, 0.26, 0.34),
		Color(0.22, 0.20, 0.30),
		0.85,
		Color(0.96, 0.78, 0.64),
		0.0024
	)

	_build_canyon_and_river(root)
	_build_canyon_pines(root, assets_ref)
	_build_horizon_perimeter(root)
	return handles


static func _build_splat_material() -> ShaderMaterial:
	var splat_rect := Rect2(-200.0, -200.0, 2800.0, 2000.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 192)

	# Ch 1 (G): Canyon pine-needle mottling & pine stand pockets
	sc.paint_mottle(1, 0.72, 0.0055, 0.45, 907)
	for py in range(-100, 1800, 180):
		for px: float in [540.0, 670.0, 1730.0, 1860.0]:
			sc.paint_circle(Vector2(px + float((py / 180) % 2) * 28.0, float(py)), 86.0, 1, 0.88, 76.0)

	# Ch 0 (R): Scree & worn rocky paths along canyon terraces
	sc.paint_mottle(0, 0.58, 0.0045, 0.54, 919)
	sc.paint_rect(Rect2(420, -200, 56, 2000), 0, 0.85, 72.0, 24.0)
	sc.paint_rect(Rect2(1924, -200, 56, 2000), 0, 0.85, 72.0, 24.0)

	# Ch 2 (B): Damp peat river-rim verges along x=760 and x=1640
	sc.paint_rect(Rect2(710, -200, 64, 2000), 2, 0.88, 68.0, 20.0)
	sc.paint_rect(Rect2(1626, -200, 64, 2000), 2, 0.88, 68.0, 20.0)

	# Ch 3 (A): Stone outcrops along cliff lips
	sc.paint_rect(Rect2(396, -200, 32, 2000), 3, 0.78, 64.0, 18.0)
	sc.paint_rect(Rect2(1972, -200, 32, 2000), 3, 0.78, 64.0, 18.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_PEAT,
		"tex_a": TEX_STONE,
		"tint_base": Color(0.72, 0.80, 0.70),
		"tint_r": Color(0.78, 0.74, 0.68),
		"tint_g": Color(0.68, 0.78, 0.66),
		"tint_b": Color(0.50, 0.48, 0.48),
		"tint_a": Color(0.72, 0.74, 0.78),
		"uv_base": 0.40,
		"uv_r": 0.48,
		"uv_g": 0.38,
		"uv_b": 0.44,
		"uv_a": 0.52,
		"side_layer": 3,
		"wet_layer": 3,
		"wobble_world_m": 1.65,
		"edge_noise_amp": 0.40,
		"blend_sharpness": 0.58,
		"fusion_softness": 0.68,
		"seam_tint_amp": 0.14,
		"dist_anti_moire": 0.78,
		"macro_var_amp": 0.17,
	})


static func _build_canyon_and_river(root: Node3D) -> void:
	# Central sunken Meuse/Brabant river channel (x = 760..1640, extended y = -1400..3000)
	_add_ground_slab(root, Rect2(740, -1400, 920, 4400), -1.75, 0.45, TEX_PEAT, 0.40, Color(0.24, 0.28, 0.36))
	var river := HD2DLib.make_water_plane(
		Vector2(920.0 / PX_PER_M, 4400.0 / PX_PER_M),
		Color(0.03, 0.10, 0.18),
		Color(0.10, 0.24, 0.34),
		Color(0.38, 0.58, 0.68)
	)
	river.position = to_3d(Vector2(1200.0, 800.0), WATER_Y)
	root.add_child(river)

	var splat_mat := _build_splat_material()

	# West & East inner pine-forested cliff banks (y = 0.0)
	_add_ground_slab(root, Rect2(420, -1400, 340, 4400), 0.0, 1.85, TEX_MOSS, 0.42, Color(0.72, 0.80, 0.70)).material_override = splat_mat
	_add_ground_slab(root, Rect2(1640, -1400, 340, 4400), 0.0, 1.85, TEX_MOSS, 0.42, Color(0.72, 0.80, 0.70)).material_override = splat_mat

	# Stone canyon cliff rims along x = 760 and x = 1640
	_add_ground_slab(root, Rect2(736, -1400, 32, 4400), 0.04, 1.90, TEX_STONE, 0.55, Color(0.68, 0.70, 0.76))
	_add_ground_slab(root, Rect2(1632, -1400, 32, 4400), 0.04, 1.90, TEX_STONE, 0.55, Color(0.68, 0.70, 0.76))

	# Steep outer canyon terraces (x < 420 and x > 1980, y = 1.35, extending ±2200px)
	_add_ground_slab(root, Rect2(-2200, -1400, 2620, 4400), 1.35, 3.15, TEX_MOSS, 0.36, Color(0.62, 0.70, 0.62)).material_override = splat_mat
	_add_ground_slab(root, Rect2(1980, -1400, 2620, 4400), 1.35, 3.15, TEX_MOSS, 0.36, Color(0.62, 0.70, 0.62)).material_override = splat_mat
	_add_ground_slab(root, Rect2(400, -1400, 28, 4400), 1.38, 1.45, TEX_STONE, 0.52, Color(0.62, 0.64, 0.70))
	_add_ground_slab(root, Rect2(1972, -1400, 28, 4400), 1.38, 1.45, TEX_STONE, 0.52, Color(0.62, 0.64, 0.70))

	# Atmospheric gorge mist
	var mist := HD2DLib.make_mist_particles(Vector3(14.0, 1.2, 34.0), 42)
	mist.position = to_3d(Vector2(1200.0, 800.0), WATER_Y + 0.95)
	root.add_child(mist)


static func _build_canyon_pines(root: Node3D, assets_ref) -> void:
	if assets_ref == null:
		return
	var pine_tex: Texture2D = assets_ref.get_tex("prop_pine_dark.png", "prop_pine_tree.png")
	if pine_tex == null:
		return
	for py in range(-400, 2100, 180):
		for px: float in [540.0, 670.0, 1730.0, 1860.0]:
			var p2 := Vector2(px + float((py / 180) % 2) * 28.0, float(py))
			var spr := HD2DLib.make_sprite3d(pine_tex, "prop_pine_dark.png", 0.068, true, 0.0, true, false)
			spr.position = to_3d(p2, ground_y_at(p2))
			root.add_child(spr)
		for px_hi: float in [240.0, 340.0, 2060.0, 2160.0]:
			var p2_hi := Vector2(px_hi, float(py) + 60.0)
			var spr_hi := HD2DLib.make_sprite3d(pine_tex, "prop_pine_dark.png", 0.072, true, 0.0, true, false)
			spr_hi.position = to_3d(p2_hi, ground_y_at(p2_hi))
			root.add_child(spr_hi)


static func _build_horizon_perimeter(root: Node3D) -> void:
	HD2DLib.build_horizon_treeline_3d(root, 65.0, 65.0, Color(0.11, 0.14, 0.20))
	var spray := HD2DLib.make_sea_spray_particles(Vector3(6.0, 0.8, 22.0), 22)
	spray.position = to_3d(Vector2(1200.0, 800.0), WATER_Y + 0.5)
	root.add_child(spray)
