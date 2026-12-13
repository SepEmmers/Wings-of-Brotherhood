extends RefCounted

## Procedural 3D diorama builder for Watchtower Hearth (`hearth`, 1280x720 interior).
## Converts the Brotherhood borderland watchtower room into a cozy, ember-lit
## Octopath-style HD-2D cutaway miniature matching WillemHouseHD2DBuilder style.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const PX_PER_M := 40.0
const ORIGIN_2D := Vector2(640.0, 360.0)

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"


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
		var m: MeshInstance3D = _add_color_rect(parent, aprons[idx], -1.48, 1.44, col, 0.98)
		m.name = "InteriorDarkSkirt_%d" % idx
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build_diorama(root: Node3D, _region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var env_pack: Dictionary = HD2DLib.setup_diorama_environment(
		root,
		Color(0.02, 0.02, 0.03),
		Color(0.03, 0.03, 0.05),
		Color(0.02, 0.02, 0.03),
		0.45,
		Color(0.84, 0.88, 1.0),
		0.0055
	)
	_configure_dark_interior_env(env_pack, Color(0.16, 0.15, 0.20))
	handles["env_pack"] = env_pack

	_build_plinth_and_floor(root)
	_build_cutaway_walls(root)
	_build_hearth_and_furnishings(root, assets_ref, handles)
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
	rough: float = 0.85,
	emit_col: Color = Color.BLACK,
	emit_energy: float = 0.0
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_color_box(Vector3(w, height, d), col, rough, emit_col, emit_energy, 0.04)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_plinth_and_floor(root: Node3D) -> void:
	# Dark charcoal diorama plinth + opaque surround skirt under the watchtower room footprint
	var plinth_r := Rect2(404, 178, 472, 358)
	var plinth := _add_color_rect(root, plinth_r, -1.48, 1.44, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(root, plinth_r, 2200.0)
	_add_box_at_rect(root, Rect2(416, 190, 448, 334), -0.06, 0.06, TEX_STONE, 0.65, Color(0.34, 0.32, 0.36))

	# Warm oak floor: Rect2(440, 212, 400, 288)
	_add_box_at_rect(root, Rect2(440, 212, 400, 288), -0.10, 0.10, TEX_OAK, 0.72, Color(0.95, 0.89, 0.80))

	# Woven Brotherhood hearth rug (552, 316, 176, 98) with gold border
	_add_color_rect(root, Rect2(552, 316, 176, 98), 0.0, 0.008, Color(0.18, 0.30, 0.24), 0.92)
	_add_color_rect(root, Rect2(556, 320, 168, 4), 0.006, 0.006, Color(0.84, 0.68, 0.34), 0.84)
	_add_color_rect(root, Rect2(556, 406, 168, 4), 0.006, 0.006, Color(0.84, 0.68, 0.34), 0.84)
	_add_color_rect(root, Rect2(556, 324, 4, 82), 0.006, 0.006, Color(0.84, 0.68, 0.34), 0.84)
	_add_color_rect(root, Rect2(720, 324, 4, 82), 0.006, 0.006, Color(0.84, 0.68, 0.34), 0.84)

	# South timber doorway threshold sill at Rect2(610, 470, 60, 38)
	_add_box_at_rect(root, Rect2(616, 486, 48, 14), 0.0, 0.06, TEX_TIMBER, 0.85, Color(0.92, 0.80, 0.62))


static func _build_wall_with_cap(parent: Node3D, rect: Rect2, height: float, cap_h: float = 0.09, cutaway_dir: Vector2 = Vector2.ZERO) -> void:
	var wm := _add_box_at_rect(parent, rect, 0.0, height, TEX_STONE, 0.65, Color(0.76, 0.75, 0.78))
	var cap_rect := Rect2(rect.position - Vector2(2, 2), rect.size + Vector2(4, 4))
	var cap := _add_box_at_rect(parent, cap_rect, height, cap_h, TEX_TIMBER, 0.78, Color(0.74, 0.66, 0.56))
	if cutaway_dir.length_squared() > 0.01:
		HD2DLib.tag_cutaway_wall(wm, cutaway_dir)
		HD2DLib.tag_cutaway_wall(cap, cutaway_dir)


static func _build_cutaway_walls(root: Node3D) -> void:
	# 2.4m North, West, East stone/timber cutaway walls (tagged for 360 orbit lowering)
	_build_wall_with_cap(root, Rect2(414, 184, 452, 30), 2.4, 0.11, Vector2(0, -1))
	_build_wall_with_cap(root, Rect2(412, 212, 28, 288), 2.4, 0.11, Vector2(-1, 0))
	_build_wall_with_cap(root, Rect2(840, 212, 28, 288), 2.4, 0.11, Vector2(1, 0))
	var dust := HD2DLib.make_ember_particles(Vector3(4.2, 1.0, 2.8), 16)
	dust.position = to_3d(Vector2(640.0, 355.0), 0.6)
	root.add_child(dust)

	# 0.38m South cutaway wall leaving doorway at Rect2(610, 470, 60, 38) open
	_build_wall_with_cap(root, Rect2(414, 498, 196, 28), 0.38, 0.06)
	_build_wall_with_cap(root, Rect2(670, 498, 196, 28), 0.38, 0.06)


static func _build_hearth_and_furnishings(root: Node3D, assets_ref, handles: Dictionary) -> void:
	# Stone & iron hearth stove: Rect2(575, 220, 110, 62)
	var hearth_rect := Rect2(575, 220, 110, 62)
	_add_box_at_rect(root, hearth_rect, 0.0, 0.24, TEX_STONE, 0.80, Color(0.76, 0.74, 0.78))
	# Back & side firebox walls
	_add_box_at_rect(root, Rect2(575, 220, 110, 24), 0.24, 1.32, TEX_STONE, 0.76)
	_add_box_at_rect(root, Rect2(575, 220, 22, 62), 0.24, 1.32, TEX_BRICK, 0.75)
	_add_box_at_rect(root, Rect2(663, 220, 22, 62), 0.24, 1.32, TEX_BRICK, 0.75)
	# Iron stove hood & chimney shaft
	_add_box_at_rect(root, Rect2(582, 222, 96, 52), 1.56, 0.42, TEX_BRICK, 0.75, Color(0.62, 0.60, 0.64))
	_add_box_at_rect(root, Rect2(598, 224, 64, 38), 1.98, 1.05, TEX_BRICK, 0.75, Color(0.58, 0.56, 0.60))
	# Timber mantel shelf
	_add_box_at_rect(root, Rect2(572, 218, 116, 68), 1.50, 0.09, TEX_TIMBER, 0.85)

	# Recessed glowing coal bed + soft halo + ember particles (NO floating make_glow_bulb!)
	_add_color_rect(root, Rect2(598, 246, 64, 30), 0.22, 0.06, Color(0.14, 0.11, 0.11), 0.95)
	var coal_bed := HD2DLib.make_color_box(Vector3(1.18, 0.08, 0.48), Color(0.88, 0.30, 0.08), 0.55, Color(1.0, 0.46, 0.12), 2.5)
	coal_bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coal_bed.position = to_3d(Vector2(630, 260), 0.28)
	coal_bed.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.18, 0.0), 0.85, Color(1.0, 0.56, 0.16), 0.26))
	root.add_child(coal_bed)
	handles["hearth_light_pos"] = to_3d(Vector2(628, 286), 0.95)

	var embers := HD2DLib.make_ember_particles(Vector3(0.45, 0.18, 0.20), 28)
	embers.position = to_3d(Vector2(630, 260), 0.42)
	root.add_child(embers)
	handles["hearth_embers"] = embers

	# Oak supply bench: Rect2(465, 255, 86, 52)
	_add_box_at_rect(root, Rect2(465, 255, 86, 52), 0.46, 0.10, TEX_OAK, 0.82, Color(0.90, 0.80, 0.66))
	for lx: float in [473.0, 543.0]:
		for ly: float in [263.0, 299.0]:
			_add_box_at_rect(root, Rect2(lx - 4, ly - 4, 8, 8), 0.0, 0.46, TEX_TIMBER, 0.90)

	# Wool blanket nest under the egg at EGG_NEST_POS (628, 354)
	_add_color_rect(root, Rect2(604, 336, 48, 36), 0.01, 0.05, Color(0.46, 0.34, 0.28), 0.94)

	if assets_ref != null:
		var btex: Texture2D = assets_ref.get_tex("prop_brotherhood_banner.png")
		if btex != null:
			for bx: float in [530.0, 750.0]:
				var bspr := HD2DLib.make_sprite3d(btex, "prop_brotherhood_banner.png", 0.044, false, 0.0, false)
				bspr.position = to_3d(Vector2(bx, 218.0), 0.85)
				root.add_child(bspr)
		var ctex: Texture2D = assets_ref.get_tex("prop_twine_cache.png")
		if ctex != null:
			var cspr := HD2DLib.make_sprite3d(ctex, "prop_twine_cache.png", 0.042, true)
			cspr.position = to_3d(Vector2(498, 280), 0.56)
			root.add_child(cspr)
