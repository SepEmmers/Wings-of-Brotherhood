extends RefCounted

## Procedural 3D diorama builder for Captain Anna's Sanctuary Council Hall (`anna_ch1_sanctuary`).
## Converts the 1280x820 Brotherhood Council Hall into a candlelit Octopath-style
## HD-2D cutaway miniature with stone & oak inlay flooring, cutaway timber-and-stone
## walls, Council Hearth Table with parchment map + flame sliver, and wall braziers.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const PX_PER_M := 40.0
const ORIGIN_2D := Vector2(640.0, 410.0)
const HALL_BOUNDS := Rect2(200, 140, 880, 520)

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"

const BRAZIER_POSITIONS := [
	Vector2(280, 168),
	Vector2(980, 168),
	Vector2(240, 560),
	Vector2(1020, 560),
]


static func ground_y_at(_p2d: Vector2) -> float:
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func _configure_dark_interior_env(env_pack: Dictionary, ambient_col: Color) -> void:
	var env: Environment = env_pack.get("env")
	if env == null:
		return
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.015, 0.024)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_col
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.02, 0.02, 0.03)


static func _add_dark_surround_skirt(parent: Node3D, outer_rect_2d: Rect2, margin_px: float = 2200.0) -> void:
	var col := Color(0.02, 0.02, 0.03)
	var x0: float = outer_rect_2d.position.x
	var y0: float = outer_rect_2d.position.y
	var x1: float = outer_rect_2d.end.x
	var y1: float = outer_rect_2d.end.y
	var total_w: float = outer_rect_2d.size.x + margin_px * 2.0
	var aprons: Array[Rect2] = [
		Rect2(x0 - margin_px, y0 - margin_px, total_w, margin_px),
		Rect2(x0 - margin_px, y1, total_w, margin_px),
		Rect2(x0 - margin_px, y0, margin_px, outer_rect_2d.size.y),
		Rect2(x1, y0, margin_px, outer_rect_2d.size.y),
	]
	for idx in range(aprons.size()):
		var m: MeshInstance3D = _add_color_rect(parent, aprons[idx], -1.55, 1.45, col, 0.98)
		m.name = "InteriorDarkSkirt_%d" % idx
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build_diorama(root: Node3D, _region_ref, _assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var env_pack: Dictionary = HD2DLib.setup_diorama_environment(
		root,
		Color(0.02, 0.02, 0.03),
		Color(0.03, 0.03, 0.05),
		Color(0.02, 0.02, 0.03),
		0.46,
		Color(0.88, 0.86, 0.96),
		0.0055
	)
	_configure_dark_interior_env(env_pack, Color(0.17, 0.15, 0.21))
	handles["env_pack"] = env_pack

	_build_plinth_and_floor(root)
	_build_cutaway_walls(root)
	_build_council_table_and_braziers(root, handles)
	return handles


static func _add_box_at_rect(
	parent: Node3D,
	rect: Rect2,
	y_bot: float,
	height: float,
	tex_path: String,
	uv_dens: float = 0.65,
	tint: Color = Color.WHITE
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, height, d), tex_path, uv_dens, 0.88, tint)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _add_color_rect(
	parent: Node3D,
	rect: Rect2,
	y_bot: float,
	height: float,
	col: Color,
	rough: float = 0.86
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_color_box(Vector3(w, height, d), col, rough, Color.BLACK, 0.0, 0.05)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_plinth_and_floor(root: Node3D) -> void:
	# Dark stone diorama plinth + opaque surround skirt under the hall footprint
	var plinth_r := HALL_BOUNDS.grow(44.0)
	var plinth := _add_color_rect(root, plinth_r, -1.55, 1.45, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(root, plinth_r, 2200.0)
	_add_box_at_rect(root, HALL_BOUNDS.grow(28.0), -0.10, 0.06, TEX_STONE, 0.55, Color(0.34, 0.34, 0.38))

	# Flagstone Council Hall floor (y_top = 0.0)
	_add_box_at_rect(root, HALL_BOUNDS, -0.10, 0.10, TEX_COBBLE, 0.62, Color(0.84, 0.80, 0.74))

	# Flush warm oak council floor inlay + gold edge border (<= 0.012m)
	_add_box_at_rect(root, Rect2(440, 260, 360, 260), -0.002, 0.008, TEX_OAK, 0.72, Color(0.92, 0.84, 0.72))
	_add_color_rect(root, Rect2(440, 260, 360, 4), 0.006, 0.004, Color(0.74, 0.58, 0.28), 0.80)
	_add_color_rect(root, Rect2(440, 516, 360, 4), 0.006, 0.004, Color(0.74, 0.58, 0.28), 0.80)
	_add_color_rect(root, Rect2(440, 264, 4, 252), 0.006, 0.004, Color(0.74, 0.58, 0.28), 0.80)
	_add_color_rect(root, Rect2(796, 264, 4, 252), 0.006, 0.004, Color(0.74, 0.58, 0.28), 0.80)


static func _build_wall_with_cap(parent: Node3D, rect: Rect2, height: float, cap_h: float = 0.10, cutaway_dir: Vector2 = Vector2.ZERO) -> void:
	var wm := _add_box_at_rect(parent, rect, 0.0, height, TEX_PLASTER, 0.62, Color(0.82, 0.78, 0.74))
	var cap_rect := Rect2(rect.position - Vector2(2, 2), rect.size + Vector2(4, 4))
	var cap := _add_box_at_rect(parent, cap_rect, height, cap_h, TEX_TIMBER, 0.78, Color(0.76, 0.68, 0.58))
	if cutaway_dir.length_squared() > 0.01:
		HD2DLib.tag_cutaway_wall(wm, cutaway_dir)
		HD2DLib.tag_cutaway_wall(cap, cutaway_dir)


static func _build_cutaway_walls(root: Node3D) -> void:
	var b := HALL_BOUNDS
	var t := 32.0
	# 2.4m North, West, East cutaway timber-and-stone walls (tagged for 360 orbit lowering)
	_build_wall_with_cap(root, Rect2(b.position.x - t, b.position.y - t, b.size.x + t * 2.0, t), 2.4, 0.11, Vector2(0, -1))
	_build_wall_with_cap(root, Rect2(b.position.x - t, b.position.y, t, b.size.y), 2.4, 0.11, Vector2(-1, 0))
	_build_wall_with_cap(root, Rect2(b.end.x, b.position.y, t, b.size.y), 2.4, 0.11, Vector2(1, 0))
	# 0.38m South cutaway lip
	_build_wall_with_cap(root, Rect2(b.position.x - t, b.end.y, b.size.x + t * 2.0, t), 0.38, 0.07)


static func _build_council_table_and_braziers(root: Node3D, handles: Dictionary) -> void:
	# Carved oak Council Hearth Table (520, 360, 176, 62)
	var tr := Rect2(520, 360, 176, 62)
	_add_box_at_rect(root, tr, 0.68, 0.12, TEX_OAK, 0.80, Color(0.84, 0.72, 0.58))
	for lx: float in [532.0, 684.0]:
		for ly: float in [370.0, 412.0]:
			_add_box_at_rect(root, Rect2(lx - 5, ly - 5, 10, 10), 0.0, 0.68, TEX_TIMBER, 0.90)

	# Parchment map spread on table
	var map_sheet := _add_color_rect(root, Rect2(632, 372, 52, 38), 0.80, 0.015, Color(0.88, 0.80, 0.62), 0.90)
	map_sheet.rotation_degrees.y = -6.0

	# Central hearth bowl + candle flame sliver + soft halo at flame height
	var bowl := HD2DLib.make_color_box(Vector3(0.48, 0.12, 0.48), Color(0.24, 0.22, 0.24), 0.55, Color.BLACK, 0.0, 0.60)
	bowl.position = to_3d(Vector2(608, 391), 0.86)
	root.add_child(bowl)
	var table_flame := HD2DLib.make_color_box(Vector3(0.06, 0.14, 0.06), Color(1.0, 0.88, 0.48), 0.25, Color(1.0, 0.76, 0.30), 2.8)
	table_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	table_flame.position = to_3d(Vector2(608, 391), 0.98)
	table_flame.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.04, 0.0), 0.54, Color(1.0, 0.76, 0.32), 0.28))
	root.add_child(table_flame)
	handles["table_flame"] = table_flame

	# Wall braziers with dish-aligned soft halos
	var brazier_flames: Array[Node3D] = []
	for bp: Vector2 in BRAZIER_POSITIONS:
		var stand := HD2DLib.make_color_box(Vector3(0.20, 0.96, 0.20), Color(0.22, 0.20, 0.22), 0.68, Color.BLACK, 0.0, 0.55)
		stand.position = to_3d(bp, 0.48)
		root.add_child(stand)
		var dish := HD2DLib.make_color_box(Vector3(0.42, 0.12, 0.42), Color(0.28, 0.24, 0.22), 0.55, Color.BLACK, 0.0, 0.65)
		dish.position = to_3d(bp, 1.00)
		root.add_child(dish)
		var coal := HD2DLib.make_color_box(Vector3(0.26, 0.08, 0.26), Color(0.92, 0.42, 0.14), 0.40, Color(1.0, 0.58, 0.18), 2.4)
		coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coal.position = to_3d(bp, 1.08)
		coal.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.06, 0.0), 0.58, Color(1.0, 0.72, 0.28), 0.28))
		root.add_child(coal)
		brazier_flames.append(coal)
	handles["brazier_flames"] = brazier_flames
