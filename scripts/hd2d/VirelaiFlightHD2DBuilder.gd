extends RefCounted

## Procedural 3D diorama builder for Virelai Flight (`flight`).
## Converts the 2400x1600 coastal & storm-ridge airspace into a vast Octopath-style
## HD-2D diorama with an open western sea channel, green cliff headlands/islands,
## coastal cobble patrol road, pine stands, and distant horizon treeline/mountain cards.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1200.0, 800.0)
const WATER_Y := -1.2
const FLIGHT_Y := 2.4

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"


static func ground_y_at(p2d: Vector2) -> float:
	if p2d.x < 420.0:
		return WATER_Y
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
		Color(0.18, 0.36, 0.62),
		Color(0.58, 0.70, 0.84),
		Color(0.48, 0.58, 0.70),
		1.15,
		Color(1.0, 0.94, 0.82),
		0.0020
	)

	_build_sea_and_cliffs(root)
	_build_headland_foliage(root, assets_ref)
	_build_horizon_perimeter(root)
	return handles


static func _build_splat_material() -> ShaderMaterial:
	var splat_rect := Rect2(360.0, -400.0, 2400.0, 2400.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 256)

	# Ch 1 (G): Coastal pine-needle stands & headland mottling
	sc.paint_mottle(1, 0.70, 0.005, 0.45, 811)
	for px in range(540, 2240, 240):
		for py in range(180, 1500, 280):
			if absf(float(px) - 1140.0) < 120.0:
				continue
			sc.paint_circle(Vector2(float(px), float(py)), 104.0, 1, 0.88, 86.0)

	# Ch 0 (R): Sandy/earthy coastal worn patches & dirt shoulders
	sc.paint_mottle(0, 0.56, 0.004, 0.56, 823)
	sc.paint_rect(Rect2(640, 1280, 320, 240), 0, 0.92, 88.0, 48.0)

	# Ch 3 (A): Damp peat rim along western sea-cliff edge
	sc.paint_rect(Rect2(420, -400, 64, 2400), 3, 0.82, 68.0, 16.0)

	# Ch 2 (B): Organically weathered coastal cobble patrol road
	sc.paint_rect(Rect2(1060, -400, 160, 2400), 2, 1.0, 64.0, 34.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_COBBLE,
		"tex_a": TEX_PEAT,
		"tint_base": Color(0.86, 0.94, 0.82),
		"tint_r": Color(0.90, 0.86, 0.78),
		"tint_g": Color(0.82, 0.90, 0.76),
		"tint_b": Color(0.92, 0.90, 0.88),
		"tint_a": Color(0.64, 0.62, 0.58),
		"uv_base": 0.38,
		"uv_r": 0.46,
		"uv_g": 0.38,
		"uv_b": 0.55,
		"uv_a": 0.44,
		"side_layer": 2,
		"wet_layer": 4,
		"wobble_world_m": 1.65,
		"edge_noise_amp": 0.40,
		"blend_sharpness": 0.58,
		"fusion_softness": 0.68,
		"seam_tint_amp": 0.14,
		"dist_anti_moire": 0.78,
		"macro_var_amp": 0.17,
	})


static func _build_sea_and_cliffs(root: Node3D) -> void:
	# Endless western sea channel & seabed (-2200..420 in X, -2200..3800 in Y)
	_add_ground_slab(root, Rect2(-2200, -2200, 2640, 6000), -2.05, 0.45, TEX_PEAT, 0.35, Color(0.26, 0.36, 0.44))
	var sea := HD2DLib.make_water_plane(
		Vector2(2640.0 / PX_PER_M, 6000.0 / PX_PER_M),
		Color(0.04, 0.14, 0.24),
		Color(0.12, 0.30, 0.44),
		Color(0.44, 0.70, 0.80)
	)
	sea.position = to_3d(Vector2(-880.0, 800.0), WATER_Y)
	root.add_child(sea)

	var splat_mat := _build_splat_material()

	# Vast splat-blended green cliff headland/island plateau extending ±2200px beyond play bounds
	_add_ground_slab(root, Rect2(420, -2200, 4180, 6000), 0.0, 1.85, TEX_MOSS, 0.38, Color(0.86, 0.94, 0.82)).material_override = splat_mat

	# Coastal stone cliff face & rim along x = 420
	_add_ground_slab(root, Rect2(408, -2200, 28, 6000), 0.03, 1.90, TEX_STONE, 0.55, Color(0.76, 0.78, 0.82))

	# Elevated coastal ridge outcrops on the east & north-east headlands for depth
	_add_ground_slab(root, Rect2(1760, 180, 640, 460), 0.55, 0.65, TEX_MOSS, 0.42, Color(0.78, 0.88, 0.74)).material_override = splat_mat
	_add_ground_slab(root, Rect2(1840, 960, 560, 480), 0.48, 0.58, TEX_MOSS, 0.42, Color(0.80, 0.88, 0.76)).material_override = splat_mat
	_add_ground_slab(root, Rect2(640, 1280, 320, 240), 0.35, 0.45, TEX_DIRT, 0.48, Color(0.88, 0.86, 0.80)).material_override = splat_mat

	# Offshore sea stacks / rocky islets in the western channel
	for islet_pos: Vector2 in [Vector2(-120, 320), Vector2(160, 880), Vector2(-240, 1260), Vector2(180, -260)]:
		var stack := HD2DLib.make_textured_cylinder(1.4, 2.2, 2.1, TEX_STONE, 0.52, 0.90)
		stack.position = to_3d(islet_pos, -0.35)
		root.add_child(stack)


static func _build_headland_foliage(root: Node3D, assets_ref) -> void:
	if assets_ref == null:
		return
	var pine_tex: Texture2D = assets_ref.get_tex("prop_pine_tree.png")
	if pine_tex == null:
		return
	for px in range(540, 2240, 240):
		for py in range(180, 1500, 280):
			if absf(float(px) - 1140.0) < 120.0:
				continue
			var p2 := Vector2(float(px), float(py))
			var spr := HD2DLib.make_sprite3d(pine_tex, "prop_pine_tree.png", 0.068, true, 0.0, true, false)
			spr.position = to_3d(p2, ground_y_at(p2))
			root.add_child(spr)


static func _build_horizon_perimeter(root: Node3D) -> void:
	HD2DLib.build_horizon_treeline_3d(root, 65.0, 65.0, Color(0.14, 0.20, 0.24))
	var spray := HD2DLib.make_sea_spray_particles(Vector3(1.5, 0.8, 22.0), 26)
	spray.position = to_3d(Vector2(470.0, 800.0), WATER_Y + 0.5)
	root.add_child(spray)
