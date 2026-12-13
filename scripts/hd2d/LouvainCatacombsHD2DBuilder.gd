extends RefCounted

## Procedural 3D diorama builder for Louvain Abbey Cathedral & Catacombs (`louvain_catacombs`).
## Builds the 3 isolated 960px cutaway interior wings:
##   Wing 0 (Nave): limestone flagstones, crimson runner, lancet windows, 8 oak pews,
##                  4 brass candelabras, crypt stairs, and sliding High Altar.
##   Wing 1 (Catacombs): damp flagstones, 4 stone pillars, West/North tapestries,
##                       5 wall torch sconces, 16 recessed tomb beds + sliding sarcophagi.
##   Wing 2 (Library): warm oak parquet, crimson runner, 7 bookshelves, 7 lecterns, Index Desk.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MapData := preload("res://scripts/regions/LouvainCatacombsMapData.gd")

const PX_PER_M := 40.0
const ORIGIN_2D := Vector2(1440.0, 450.0)

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"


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


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var env_pack: Dictionary = HD2DLib.setup_diorama_environment(
		root,
		Color(0.02, 0.02, 0.03),
		Color(0.03, 0.03, 0.05),
		Color(0.02, 0.02, 0.03),
		0.36,
		Color(0.76, 0.82, 0.98),
		0.0065
	)
	_configure_dark_interior_env(env_pack, Color(0.14, 0.14, 0.19))
	handles["env_pack"] = env_pack

	var active_floor: int = 0
	if region_ref != null and "current_floor" in region_ref:
		active_floor = clampi(int(region_ref.current_floor), 0, 2)

	var floor_roots: Dictionary = {}
	for fi in range(3):
		var froot := Node3D.new()
		froot.name = "FloorRoot_%d" % fi
		froot.visible = (fi == active_floor)
		root.add_child(froot)
		floor_roots[fi] = froot
	handles["floor_roots"] = floor_roots

	var bounds: Array[Rect2] = MapData.get_chamber_bounds()
	_build_wing0_nave(floor_roots[0], bounds[0], handles, assets_ref)
	_build_wing1_catacombs(floor_roots[1], bounds[1], handles, assets_ref)
	_build_wing2_library(floor_roots[2], bounds[2], handles, assets_ref)
	return handles


static func _add_box_at_rect(
	parent: Node3D,
	rect: Rect2,
	y_bot: float,
	height: float,
	tex_path: String,
	uv_dens: float = 0.60,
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
	rough: float = 0.86,
	emit_col: Color = Color.BLACK,
	emit_energy: float = 0.0
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_color_box(Vector3(w, height, d), col, rough, emit_col, emit_energy, 0.05)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_stone_cutaway_walls(
	parent: Node3D,
	b: Rect2,
	wall_h: float,
	south_lip_h: float,
	tint: Color,
	south_gap: Rect2 = Rect2(),
	wall_tex: String = TEX_STONE
) -> void:
	var t := 32.0
	# North, West, East full-height cutaway walls (tagged for 360-degree camera orbit lowering)
	var nw := HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t, b.position.y - t, b.size.x + t * 2.0, t), 0.0, wall_h, wall_tex, 0.55, tint), Vector2(0, -1))
	var ww := HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t, b.position.y, t, b.size.y), 0.0, wall_h, wall_tex, 0.55, tint), Vector2(-1, 0))
	var ew := HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.end.x, b.position.y, t, b.size.y), 0.0, wall_h, wall_tex, 0.55, tint), Vector2(1, 0))
	# Dark coping cap along top of cutaway walls
	var cap_col := tint.darkened(0.28)
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t - 2.0, b.position.y - t - 2.0, b.size.x + t * 2.0 + 4.0, t + 4.0), wall_h, 0.10, wall_tex, 0.70, cap_col), Vector2(0, -1))
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t - 2.0, b.position.y, t + 4.0, b.size.y), wall_h, 0.10, wall_tex, 0.70, cap_col), Vector2(-1, 0))
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.end.x - 2.0, b.position.y, t + 4.0, b.size.y), wall_h, 0.10, wall_tex, 0.70, cap_col), Vector2(1, 0))
	var _unused := [nw, ww, ew]

	# Low cutaway South lip (split around doorway gap if provided)
	if south_gap.size.x > 1.0:
		var left_w := south_gap.position.x - (b.position.x - t)
		if left_w > 1.0:
			_add_box_at_rect(parent, Rect2(b.position.x - t, b.end.y, left_w, t), 0.0, south_lip_h, wall_tex, 0.55, tint)
		var right_x := south_gap.end.x
		var right_w := (b.end.x + t) - right_x
		if right_w > 1.0:
			_add_box_at_rect(parent, Rect2(right_x, b.end.y, right_w, t), 0.0, south_lip_h, wall_tex, 0.55, tint)
	else:
		_add_box_at_rect(parent, Rect2(b.position.x - t, b.end.y, b.size.x + t * 2.0, t), 0.0, south_lip_h, wall_tex, 0.55, tint)


static func _build_wing0_nave(root: Node3D, b: Rect2, handles: Dictionary, assets_ref) -> void:
	# Dark diorama plinth + opaque surround skirt
	var plinth_r: Rect2 = b.grow(42.0)
	var plinth := _add_color_rect(root, plinth_r, -1.55, 1.45, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(root, plinth_r, 2200.0)
	# Nave limestone flagstone floor (y_top = 0.0)
	_add_box_at_rect(root, b, -0.10, 0.10, TEX_COBBLE, 0.62, Color(0.76, 0.75, 0.80))

	# Flush crimson sanctuary carpet + gold trim (<= 0.012m so contact shadows never clip)
	_add_color_rect(root, Rect2(436, 224, 88, 576), 0.0, 0.008, Color(0.46, 0.14, 0.16), 0.92)
	_add_color_rect(root, Rect2(436, 224, 4, 576), 0.006, 0.004, Color(0.74, 0.58, 0.24), 0.82)
	_add_color_rect(root, Rect2(520, 224, 4, 576), 0.006, 0.004, Color(0.74, 0.58, 0.24), 0.82)
	# Flush chancel apron
	_add_color_rect(root, Rect2(256, 152, 448, 128), 0.0, 0.005, Color(0.84, 0.80, 0.72), 0.86)

	# Cutaway stone walls (2.5m N/W/E, 0.38m S lip, open at NAVE_EXIT_RECT)
	_build_stone_cutaway_walls(root, b, 2.5, 0.38, Color(0.62, 0.60, 0.66), MapData.NAVE_EXIT_RECT)

	# Exit portal threshold (carved oak double doors & brass handles)
	var dr := MapData.NAVE_EXIT_RECT
	_add_box_at_rect(root, dr, 0.0, 0.06, TEX_TIMBER, 0.85, Color(0.78, 0.62, 0.44))
	_add_color_rect(root, Rect2(dr.get_center().x - 8, dr.get_center().y - 3, 5, 5), 0.06, 0.03, Color(0.88, 0.72, 0.28), 0.45)
	_add_color_rect(root, Rect2(dr.get_center().x + 3, dr.get_center().y - 3, 5, 5), 0.06, 0.03, Color(0.88, 0.72, 0.28), 0.45)

	# Four stained-glass lancet windows along the North wall
	for wx: float in [240.0, 360.0, 600.0, 720.0]:
		var wpos := to_3d(Vector2(wx, b.position.y), 1.45)
		var frame := HD2DLib.make_color_box(Vector3(0.76, 1.10, 0.06), Color(0.16, 0.14, 0.18), 0.85)
		frame.position = wpos + Vector3(0.0, 0.0, 0.03)
		root.add_child(frame)
		var glass := HD2DLib.make_color_box(Vector3(0.58, 0.92, 0.04), Color(0.28, 0.56, 0.88), 0.28, Color(0.45, 0.68, 0.98), 1.35)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glass.position = wpos + Vector3(0.0, 0.0, 0.065)
		root.add_child(glass)
		var gold_inlay := HD2DLib.make_color_box(Vector3(0.24, 0.52, 0.04), Color(0.92, 0.72, 0.28), 0.30, Color(0.96, 0.78, 0.32), 1.45)
		gold_inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gold_inlay.position = wpos + Vector3(0.0, 0.0, 0.085)
		root.add_child(gold_inlay)
		root.add_child(HD2DLib.make_god_ray_beam(wpos + Vector3(0.18, -0.15, 1.55), 3.4, 0.68, Color(0.76, 0.88, 1.0, 0.09)))

	# 8 oak pews
	for pw: Rect2 in MapData.get_nave_pews():
		_add_box_at_rect(root, pw, 0.0, 0.42, TEX_OAK, 0.85, Color(0.76, 0.58, 0.42))
		_add_box_at_rect(root, Rect2(pw.position.x, pw.position.y, pw.size.x, 10.0), 0.42, 0.56, TEX_TIMBER, 0.85, Color(0.72, 0.54, 0.38))

	# Crypt stairs under the High Altar (visible once altar slides)
	var stairs_node := Node3D.new()
	stairs_node.name = "NaveCryptStairs"
	stairs_node.position = to_3d(MapData.ALTAR_STAIRS_POS, 0.0)
	var stair_dark := HD2DLib.make_color_box(Vector3(1.15, 0.02, 1.25), Color(0.04, 0.04, 0.06), 0.95)
	stair_dark.position = Vector3(0.0, 0.01, 0.0)
	stairs_node.add_child(stair_dark)
	for si in range(4):
		var step := HD2DLib.make_textured_box(Vector3(1.02, 0.04, 0.24), TEX_STONE, 0.75, 0.88)
		step.position = Vector3(0.0, 0.025 - float(si) * 0.012, -0.36 + float(si) * 0.24)
		stairs_node.add_child(step)
	stairs_node.visible = false
	root.add_child(stairs_node)
	handles["nave_crypt_stairs"] = stairs_node

	# Dynamic sliding High Altar
	var altar_pivot := Node3D.new()
	altar_pivot.name = "HighAltarPivot"
	altar_pivot.position = to_3d(MapData.ALTAR_POS, 0.0)
	var altar_base := HD2DLib.make_textured_box(Vector3(2.40, 0.96, 1.05), TEX_STONE, 0.65, 0.85)
	altar_base.position = Vector3(0.0, 0.48, 0.0)
	altar_pivot.add_child(altar_base)
	var altar_slab := HD2DLib.make_textured_box(Vector3(2.56, 0.14, 1.18), TEX_STONE, 0.65, 0.80)
	altar_slab.position = Vector3(0.0, 1.03, 0.0)
	altar_pivot.add_child(altar_slab)
	var altar_cloth := HD2DLib.make_color_box(Vector3(1.40, 0.56, 1.12), Color(0.56, 0.14, 0.16), 0.90)
	altar_cloth.position = Vector3(0.0, 0.68, 0.02)
	altar_pivot.add_child(altar_cloth)
	if assets_ref != null:
		var altar_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_stained_altar.png"), "prop_stained_altar.png", 0.048, true, 0.0, true, false)
		altar_spr.position = Vector3(0.0, 1.10, 0.0)
		altar_pivot.add_child(altar_spr)
	root.add_child(altar_pivot)
	handles["high_altar_pivot"] = altar_pivot

	# 4 brass candelabras (flame slivers + soft halos at flame height, no white spheres)
	var candle_flames: Array[Node3D] = []
	for cp: Vector2 in MapData.get_nave_candles():
		var stand_base := HD2DLib.make_color_box(Vector3(0.38, 0.14, 0.38), Color(0.68, 0.54, 0.24), 0.42, Color.BLACK, 0.0, 0.72)
		stand_base.position = to_3d(cp, 0.07)
		root.add_child(stand_base)
		var stem := HD2DLib.make_color_box(Vector3(0.12, 0.92, 0.12), Color(0.76, 0.60, 0.26), 0.38, Color.BLACK, 0.0, 0.78)
		stem.position = to_3d(cp, 0.56)
		root.add_child(stem)
		var crossbar := HD2DLib.make_color_box(Vector3(0.54, 0.08, 0.10), Color(0.76, 0.60, 0.26), 0.38, Color.BLACK, 0.0, 0.78)
		crossbar.position = to_3d(cp, 1.04)
		root.add_child(crossbar)

		var flame_group := Node3D.new()
		flame_group.position = to_3d(cp, 1.18)
		for dx: float in [-0.20, 0.0, 0.20]:
			var taper := HD2DLib.make_color_box(Vector3(0.05, 0.14, 0.05), Color(0.92, 0.88, 0.74), 0.70)
			taper.position = to_3d(cp, 1.12) + Vector3(dx, 0.0, 0.0)
			root.add_child(taper)
			var fsliver := HD2DLib.make_color_box(Vector3(0.036, 0.095, 0.036), Color(1.0, 0.88, 0.48), 0.25, Color(1.0, 0.76, 0.30), 2.8)
			fsliver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fsliver.position = Vector3(dx, 0.05, 0.0)
			flame_group.add_child(fsliver)
		flame_group.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.07, 0.0), 0.52, Color(1.0, 0.76, 0.32), 0.28))
		flame_group.visible = false
		root.add_child(flame_group)
		candle_flames.append(flame_group)
	handles["nave_candle_flames"] = candle_flames


static func _build_wing1_catacombs(root: Node3D, b: Rect2, handles: Dictionary, assets_ref) -> void:
	var plinth_r: Rect2 = b.grow(42.0)
	var plinth := _add_color_rect(root, plinth_r, -1.55, 1.45, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(root, plinth_r, 2200.0)
	_add_box_at_rect(root, b, -0.10, 0.10, TEX_BASALT, 0.60, Color(0.84, 0.84, 0.90))
	_build_stone_cutaway_walls(root, b, 2.5, 0.38, Color(0.78, 0.78, 0.86), Rect2(), TEX_BASALT)

	# Crypt stairs up at south bay
	if assets_ref != null:
		var st_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crypt_stairs.png"), "prop_crypt_stairs.png", 0.050, true, 0.0, true, false)
		st_spr.position = to_3d(MapData.CRYPT_STAIRS_UP_POS, 0.0)
		root.add_child(st_spr)

	# 4 stone pillars
	for pp: Vector2 in MapData.get_crypt_pillars():
		var p_plinth := HD2DLib.make_textured_box(Vector3(0.86, 0.22, 0.86), TEX_STONE, 0.65, 0.88)
		p_plinth.position = to_3d(pp, 0.11)
		root.add_child(p_plinth)
		var shaft := HD2DLib.make_textured_cylinder(0.32, 0.36, 2.25, TEX_STONE, 0.65, 0.88)
		shaft.position = to_3d(pp, 1.34)
		root.add_child(shaft)
		var cap := HD2DLib.make_textured_box(Vector3(0.84, 0.20, 0.84), TEX_STONE, 0.65, 0.88)
		cap.position = to_3d(pp, 2.52)
		root.add_child(cap)

	# West & North Tapestries mounted on walls
	if assets_ref != null:
		var tap_w := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crypt_tapestry.png"), "prop_crypt_tapestry.png", 0.052, true, 0.0, false, false)
		tap_w.rotation_degrees.y = 90.0
		tap_w.position = to_3d(MapData.TAPESTRY_W_POS + Vector2(6.0, 0.0), 0.75)
		root.add_child(tap_w)

		var tap_n := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crypt_tapestry_treasure.png", "prop_crypt_tapestry.png"), "prop_crypt_tapestry_treasure.png", 0.052, true, 0.0, false, false)
		tap_n.position = to_3d(MapData.TAPESTRY_N_POS + Vector2(0.0, 14.0), 0.75)
		root.add_child(tap_n)

	# Dart slits on East/West walls
	for ds: Dictionary in MapData.get_dart_slits():
		var dp := Vector2(ds["pos"])
		var slit := HD2DLib.make_color_box(Vector3(0.14, 0.28, 0.28), Color(0.08, 0.06, 0.08), 0.90)
		slit.position = to_3d(dp, 0.62)
		root.add_child(slit)

	# 5 wall/bay torch sconces
	var torch_flames: Array[Node3D] = []
	for tp: Vector2 in MapData.get_crypt_torches():
		var post := HD2DLib.make_color_box(Vector3(0.16, 1.05, 0.16), Color(0.22, 0.20, 0.22), 0.72, Color.BLACK, 0.0, 0.45)
		post.position = to_3d(tp, 0.525)
		root.add_child(post)
		var bowl := HD2DLib.make_color_box(Vector3(0.32, 0.12, 0.32), Color(0.28, 0.24, 0.22), 0.60, Color.BLACK, 0.0, 0.60)
		bowl.position = to_3d(tp, 1.08)
		root.add_child(bowl)

		var flame := Node3D.new()
		flame.position = to_3d(tp, 1.18)
		var fsliver := HD2DLib.make_color_box(Vector3(0.07, 0.16, 0.07), Color(1.0, 0.84, 0.40), 0.25, Color(1.0, 0.70, 0.24), 2.8)
		fsliver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.add_child(fsliver)
		flame.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.04, 0.0), 0.54, Color(1.0, 0.72, 0.28), 0.28))
		flame.visible = false
		root.add_child(flame)
		torch_flames.append(flame)
	handles["crypt_torch_flames"] = torch_flames

	# 16 recessed tomb beds + sliding 3D stone sarcophagi + under-grave reveals
	var graves_dict: Dictionary = {}
	var traps_dict: Dictionary = {}
	for g: Dictionary in MapData.get_graves_data():
		var gid := String(g["id"])
		var gp := Vector2(g["pos"])
		var sec := String(g.get("secret", ""))

		# Flush recessed pit rim (<= 0.008m)
		_add_color_rect(root, Rect2(gp - Vector2(22, 23), Vector2(44, 46)), 0.0, 0.006, Color(0.07, 0.07, 0.10), 0.95)

		# Under-grave reveal: library ladder, treasure chest, or iron spike pit
		if sec == "library":
			var lad_node := Node3D.new()
			lad_node.position = to_3d(MapData.CRYPT_LADDER_DOWN_POS, 0.0)
			if assets_ref != null:
				var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_hidden_ladder.png"), "prop_hidden_ladder.png", 0.048, false, 0.15, true, false)
				lad_node.add_child(lspr)
			lad_node.visible = false
			root.add_child(lad_node)
			handles["crypt_library_ladder"] = lad_node
		elif sec == "treasure":
			var tr_node := Node3D.new()
			tr_node.position = to_3d(MapData.CRYPT_TREASURE_POS, 0.0)
			if assets_ref != null:
				var cspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_treasure_chest_closed.png"), "prop_treasure_chest_closed.png", 0.046, true, 0.15, true, true, 0.34, 0.22)
				tr_node.add_child(cspr)
				handles["crypt_treasure_spr"] = cspr
			var thalo := HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.36, 0.0), 0.64, Color(1.0, 0.86, 0.34), 0.28)
			tr_node.add_child(thalo)
			handles["crypt_treasure_halo"] = thalo
			tr_node.visible = false
			root.add_child(tr_node)
			handles["crypt_treasure_node"] = tr_node
		else:
			var spike_node := Node3D.new()
			spike_node.position = to_3d(gp, 0.01)
			for sx: float in [-0.22, 0.0, 0.22]:
				for sz: float in [-0.22, 0.0, 0.22]:
					var spk := HD2DLib.make_color_box(Vector3(0.06, 0.34, 0.06), Color(0.58, 0.60, 0.64), 0.45, Color.BLACK, 0.0, 0.70)
					spk.position = Vector3(sx, 0.14, sz)
					spike_node.add_child(spk)
			spike_node.visible = false
			root.add_child(spike_node)
			traps_dict[gid] = spike_node

		# 3D stone sarcophagus slab + crest Sprite3D
		var sarc := Node3D.new()
		sarc.name = "Sarcophagus_%s" % gid
		sarc.position = to_3d(gp, 0.0)
		var slab_base := HD2DLib.make_textured_box(Vector3(0.98, 0.34, 1.04), TEX_STONE, 0.72, 0.86)
		slab_base.position = Vector3(0.0, 0.17, 0.0)
		sarc.add_child(slab_base)
		var lid := HD2DLib.make_textured_box(Vector3(0.86, 0.12, 0.94), TEX_STONE, 0.75, 0.82)
		lid.position = Vector3(0.0, 0.40, 0.0)
		sarc.add_child(lid)
		if assets_ref != null:
			var crest_name := "prop_sarcophagus_%s.png" % String(g["crest"])
			var crest_spr := HD2DLib.make_sprite3d(assets_ref.get_tex(crest_name), crest_name, 0.038, false, 0.0, true, false)
			crest_spr.position = Vector3(0.0, 0.44, 0.05)
			sarc.add_child(crest_spr)
		root.add_child(sarc)
		graves_dict[gid] = sarc

	handles["crypt_graves"] = graves_dict
	handles["crypt_traps"] = traps_dict


static func _build_wing2_library(root: Node3D, b: Rect2, handles: Dictionary, assets_ref) -> void:
	var plinth_r: Rect2 = b.grow(42.0)
	var plinth := _add_color_rect(root, plinth_r, -1.55, 1.45, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(root, plinth_r, 2200.0)
	# Warm oak library floor
	_add_box_at_rect(root, b, -0.10, 0.10, TEX_OAK, 0.70, Color(0.90, 0.82, 0.72))
	# Flush central crimson/gold carpet runner (<= 0.012m)
	_add_color_rect(root, Rect2(2352, 168, 96, 588), 0.0, 0.008, Color(0.36, 0.16, 0.18), 0.92)
	_add_color_rect(root, Rect2(2352, 168, 4, 588), 0.006, 0.004, Color(0.76, 0.60, 0.26), 0.82)
	_add_color_rect(root, Rect2(2444, 168, 4, 588), 0.006, 0.004, Color(0.76, 0.60, 0.26), 0.82)

	_build_stone_cutaway_walls(root, b, 2.5, 0.38, Color(0.58, 0.52, 0.50))

	# Library ladder up
	if assets_ref != null:
		var lad_up := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_hidden_ladder.png"), "prop_hidden_ladder.png", 0.048, false, 0.10, true, false)
		lad_up.position = to_3d(MapData.LIBRARY_LADDER_UP_POS, 0.0)
		root.add_child(lad_up)

	# 7 tall oak bookshelves with colored book spine rows
	for sh: Dictionary in MapData.get_library_shelves():
		var sr: Rect2 = sh["rect"]
		_add_box_at_rect(root, sr, 0.0, 1.85, TEX_TIMBER, 0.75, Color(0.84, 0.72, 0.60))
		for row_y: float in [0.42, 0.92, 1.42]:
			var book_row := HD2DLib.make_color_box(
				Vector3((sr.size.x - 16.0) / PX_PER_M, 0.28, 0.14),
				Color(0.54, 0.22, 0.18),
				0.84
			)
			book_row.position = to_3d(Vector2(sr.get_center().x, sr.end.y - 4.0), row_y)
			root.add_child(book_row)

	# 7 parish lecterns
	var lectern_halos: Dictionary = {}
	for lc: Dictionary in MapData.get_library_lecterns():
		var lp := Vector2(lc["pos"])
		var yr := String(lc["year"])
		var post := HD2DLib.make_textured_box(Vector3(0.30, 0.92, 0.30), TEX_TIMBER, 0.85, 0.84)
		post.position = to_3d(lp, 0.46)
		root.add_child(post)
		var desk := HD2DLib.make_textured_box(Vector3(0.68, 0.10, 0.48), TEX_OAK, 0.85, 0.82)
		desk.rotation_degrees.x = 18.0
		desk.position = to_3d(lp, 0.95)
		root.add_child(desk)
		var folio := HD2DLib.make_color_box(Vector3(0.46, 0.05, 0.34), Color(0.88, 0.82, 0.66), 0.88)
		folio.rotation_degrees.x = 18.0
		folio.position = to_3d(lp, 1.00)
		root.add_child(folio)
		var halo := HD2DLib.make_soft_glow_halo(to_3d(lp, 1.18), 0.52, Color(0.98, 0.82, 0.32), 0.30)
		halo.visible = false
		root.add_child(halo)
		lectern_halos[yr] = halo
	handles["library_lectern_halos"] = lectern_halos

	# Central Index Desk + candle
	var ip := MapData.INDEX_DESK_POS
	_add_box_at_rect(root, Rect2(ip - Vector2(24, 16), Vector2(48, 32)), 0.0, 0.78, TEX_OAK, 0.82, Color(0.86, 0.74, 0.58))
	var idx_candle := HD2DLib.make_color_box(Vector3(0.08, 0.18, 0.08), Color(0.92, 0.88, 0.74), 0.70)
	idx_candle.position = to_3d(ip + Vector2(12, -4), 0.87)
	root.add_child(idx_candle)
	var idx_flame := HD2DLib.make_color_box(Vector3(0.032, 0.08, 0.032), Color(1.0, 0.88, 0.48), 0.25, Color(1.0, 0.78, 0.32), 2.6)
	idx_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	idx_flame.position = to_3d(ip + Vector2(12, -4), 1.00)
	idx_flame.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.02, 0.0), 0.30, Color(1.0, 0.78, 0.34), 0.24))
	root.add_child(idx_flame)
