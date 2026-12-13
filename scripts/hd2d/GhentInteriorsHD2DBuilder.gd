extends RefCounted

## Procedural 3D cutaway diorama builder for the 8-Wing Ghent Interior Suite (`ghent_interiors`).
## Builds all 8 isolated 960 x 720 cutaway interior rooms in a 4 x 2 grid with auto-lowering
## N/W/E cutaway walls (tagged via HD2DStageBuilder.tag_cutaway_wall), bespoke architectural
## hero assemblies, HD2DPropFactory multi-part furniture, stained-glass god-rays, and glow halos.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const PropFactory := preload("res://scripts/hd2d/HD2DPropFactory.gd")
const MapData := preload("res://scripts/regions/GhentInteriorsMapData.gd")

const PX_PER_M := 40.0
const ORIGIN_2D := Vector2(1920.0, 720.0)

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
		var m: MeshInstance3D = _add_color_rect(parent, aprons[idx], -1.40, 1.30, col, 0.98)
		m.name = "InteriorDarkSkirt_%d" % idx
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build_diorama(root: Node3D, region_ref, _assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var env_pack: Dictionary = HD2DLib.setup_diorama_environment(
		root,
		Color(0.02, 0.02, 0.03),
		Color(0.03, 0.03, 0.05),
		Color(0.02, 0.02, 0.03),
		0.42,
		Color(0.92, 0.86, 0.78),
		0.0055
	)
	_configure_dark_interior_env(env_pack, Color(0.16, 0.15, 0.19))
	handles["env_pack"] = env_pack

	var active_wid: String = "tavern"
	if region_ref != null and "current_wing_id" in region_ref:
		active_wid = MapData.normalize_wing_id(String(region_ref.current_wing_id))

	var wing_roots: Dictionary = {}
	handles["wing_roots"] = wing_roots

	for wid: String in MapData.WING_ORDER:
		var wroot := Node3D.new()
		wroot.name = "WingRoot_%s" % wid
		wroot.visible = (wid == active_wid)
		root.add_child(wroot)
		wing_roots[wid] = wroot

	_build_wing_tavern(wing_roots["tavern"], handles)
	_build_wing_gravensteen(wing_roots["gravensteen"], handles)
	_build_wing_ghent_vault(wing_roots["ghent_vault"], handles)
	_build_wing_st_bavo(wing_roots["st_bavo"], handles)
	_build_wing_belfry(wing_roots["belfry"], handles)
	_build_wing_vleeshuis(wing_roots["vleeshuis"], handles)
	_build_wing_foundry(wing_roots["foundry"], handles)
	_build_wing_beguinage(wing_roots["beguinage"], handles)
	return handles


static func _add_box_at_rect(
	parent: Node3D,
	rect: Rect2,
	y_bot: float,
	height: float,
	tex_path: String,
	uv_dens: float = 0.62,
	tint: Color = Color.WHITE
) -> MeshInstance3D:
	var w: float = maxf(0.05, rect.size.x / PX_PER_M)
	var d: float = maxf(0.05, rect.size.y / PX_PER_M)
	var m: MeshInstance3D = HD2DLib.make_textured_box(Vector3(w, height, d), tex_path, uv_dens, 0.88, tint)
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
	emit_energy: float = 0.0,
	metallic: float = 0.06
) -> MeshInstance3D:
	var w: float = maxf(0.04, rect.size.x / PX_PER_M)
	var d: float = maxf(0.04, rect.size.y / PX_PER_M)
	var m: MeshInstance3D = HD2DLib.make_color_box(Vector3(w, height, d), col, rough, emit_col, emit_energy, metallic)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _place_prop(parent: Node3D, tex_name: String, pos2d: Vector2, pixel_size: float = 0.054, rot_y_deg: float = 0.0, emissive: float = 0.0) -> Node3D:
	var node: Node3D = PropFactory.build_prop_3d(tex_name, pixel_size, emissive)
	node.position = to_3d(pos2d, 0.0)
	if not is_zero_approx(rot_y_deg):
		node.rotation_degrees.y = rot_y_deg
	parent.add_child(node)
	return node


static func _build_room_shell(
	parent: Node3D,
	wing_id: String,
	floor_tex: String,
	floor_tint: Color,
	wall_tex: String,
	wall_tint: Color,
	wall_h: float = 2.6
) -> Rect2:
	var b: Rect2 = MapData.get_wing_bounds(wing_id)
	var t: float = 30.0
	var south_lip_h: float = 0.36

	# Dark plinth, seamless dark surround skirt & floor slab (y_top = 0.0)
	var plinth_rect: Rect2 = b.grow(40.0)
	var plinth_m: MeshInstance3D = _add_color_rect(parent, plinth_rect, -1.40, 1.30, Color(0.02, 0.02, 0.03), 0.98)
	plinth_m.name = "InteriorPlinth_%s" % wing_id
	plinth_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(parent, plinth_rect, 2200.0)
	_add_box_at_rect(parent, b, -0.10, 0.10, floor_tex, 0.64, floor_tint)

	# Full-height cutaway N/W/E walls tagged for HD2DRegionHost auto-lowering
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t, b.position.y - t, b.size.x + t * 2.0, t), 0.0, wall_h, wall_tex, 0.56, wall_tint), Vector2(0, -1))
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t, b.position.y, t, b.size.y), 0.0, wall_h, wall_tex, 0.56, wall_tint), Vector2(-1, 0))
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.end.x, b.position.y, t, b.size.y), 0.0, wall_h, wall_tex, 0.56, wall_tint), Vector2(1, 0))

	# Wall coping trim
	var cap_col: Color = wall_tint.darkened(0.28)
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t - 2.0, b.position.y - t - 2.0, b.size.x + t * 2.0 + 4.0, t + 4.0), wall_h, 0.10, wall_tex, 0.72, cap_col), Vector2(0, -1))
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.position.x - t - 2.0, b.position.y, t + 4.0, b.size.y), wall_h, 0.10, wall_tex, 0.72, cap_col), Vector2(-1, 0))
	HD2DLib.tag_cutaway_wall(_add_box_at_rect(parent, Rect2(b.end.x - 2.0, b.position.y, t + 4.0, b.size.y), wall_h, 0.10, wall_tex, 0.72, cap_col), Vector2(1, 0))

	# Low cutaway South lip split around the exit doorway
	var gap: Rect2 = MapData.get_exit_rect(wing_id)
	var left_w: float = gap.position.x - (b.position.x - t)
	if left_w > 1.0:
		_add_box_at_rect(parent, Rect2(b.position.x - t, b.end.y, left_w, t), 0.0, south_lip_h, wall_tex, 0.56, wall_tint)
	var right_w: float = (b.end.x + t) - gap.end.x
	if right_w > 1.0:
		_add_box_at_rect(parent, Rect2(gap.end.x, b.end.y, right_w, t), 0.0, south_lip_h, wall_tex, 0.56, wall_tint)

	# Carved oak exit doorway threshold + brass handles
	_add_box_at_rect(parent, gap, 0.0, 0.06, TEX_TIMBER, 0.85, Color(0.80, 0.64, 0.44))
	_add_color_rect(parent, Rect2(gap.get_center().x - 8.0, gap.get_center().y - 3.0, 5.0, 5.0), 0.06, 0.03, Color(0.88, 0.72, 0.28), 0.42, Color.BLACK, 0.0, 0.65)
	_add_color_rect(parent, Rect2(gap.get_center().x + 3.0, gap.get_center().y - 3.0, 5.0, 5.0), 0.06, 0.03, Color(0.88, 0.72, 0.28), 0.42, Color.BLACK, 0.0, 0.65)
	return b


static func _build_wing_tavern(root: Node3D, handles: Dictionary) -> void:
	var b: Rect2 = _build_room_shell(root, "tavern", TEX_OAK, Color(0.88, 0.74, 0.58), TEX_BRICK, Color(0.84, 0.72, 0.62), 2.55)
	# Back-room rug under Fence Joris's booth
	_add_color_rect(root, Rect2(b.end.x - 166.0, b.position.y + 32.0, 144.0, 140.0), 0.018, 0.008, Color(0.42, 0.16, 0.14), 0.92)

	for f: Dictionary in MapData.get_wing_furniture("tavern"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		match kind:
			"hearth":
				_place_prop(root, "prop_hearth.png", fr.get_center(), 0.072, 0.0, 0.8)
				var hglow: MeshInstance3D = HD2DLib.make_soft_glow_halo(to_3d(fr.get_center() + Vector2(0.0, 14.0), 0.55), 1.35, Color(1.0, 0.58, 0.18), 0.36)
				root.add_child(hglow)
				handles["tavern_hearth_halo"] = hglow
			"counter":
				_add_box_at_rect(root, fr, 0.0, 0.84, TEX_TIMBER, 0.82, Color(0.84, 0.68, 0.50))
				_add_box_at_rect(root, fr.grow(3.0), 0.84, 0.10, TEX_OAK, 0.85, Color(0.96, 0.84, 0.66))
			"keg_rack":
				_place_prop(root, "prop_ale_barrel_rack.png", fr.get_center(), 0.062)
			"booth_wall":
				_add_box_at_rect(root, fr, 0.0, 1.85, TEX_TIMBER, 0.78, Color(0.76, 0.62, 0.48))
			_:
				_place_prop(root, "prop_tavern_table.png", fr.get_center(), 0.062)


static func _build_wing_gravensteen(root: Node3D, handles: Dictionary) -> void:
	var b: Rect2 = _build_room_shell(root, "gravensteen", TEX_COBBLE, Color(0.72, 0.74, 0.80), TEX_STONE, Color(0.64, 0.66, 0.72), 2.75)
	# Heraldic crimson & gold wall banners along North wall
	for bx: float in [b.position.x + 220.0, b.position.x + 420.0, b.end.x - 86.0]:
		var ban: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.78, 1.35, 0.06), Color(0.62, 0.14, 0.16), 0.84)
		ban.name = "GravensteenWallBanner"
		ban.position = to_3d(Vector2(bx, b.position.y + 4.0), 1.55)
		root.add_child(ban)
		var trim: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.28, 0.52, 0.08), Color(0.88, 0.70, 0.26), 0.45, Color.BLACK, 0.0, 0.55)
		trim.name = "GravensteenBannerTrim"
		trim.position = to_3d(Vector2(bx, b.position.y + 6.0), 1.62)
		root.add_child(trim)

	# Secondary Hatchling Drain Culvert grate on West wall
	_place_prop(root, "prop_dragon_vent_grate.png", Vector2(b.position.x + 12.0, b.position.y + 272.0), 0.060, 90.0)

	for f: Dictionary in MapData.get_wing_furniture("gravensteen"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		match kind:
			"cell_bars":
				_place_prop(root, "prop_hunter_cage.png", fr.get_center(), 0.070)
			"chest":
				var ch_node: Node3D = _place_prop(root, "prop_treasure_chest_closed.png", fr.get_center(), 0.062)
				var ch_halo: MeshInstance3D = HD2DLib.make_soft_glow_halo(to_3d(fr.get_center(), 0.55), 0.78, Color(1.0, 0.84, 0.34), 0.30)
				root.add_child(ch_halo)
				handles["grav_chest_node"] = ch_node
				handles["grav_chest_halo"] = ch_halo
			"desk":
				_place_prop(root, "prop_archive_desk.png", fr.get_center(), 0.062)
			"rack":
				_place_prop(root, "prop_garrison_rack.png", fr.get_center(), 0.058)
			"pillar":
				var shaft: MeshInstance3D = HD2DLib.make_textured_cylinder(0.32, 0.36, 2.55, TEX_STONE, 0.65, 0.88)
				shaft.position = to_3d(fr.get_center(), 1.275)
				root.add_child(shaft)


static func _build_wing_ghent_vault(root: Node3D, handles: Dictionary) -> void:
	var b: Rect2 = _build_room_shell(root, "ghent_vault", TEX_BASALT, Color(0.76, 0.78, 0.86), TEX_BASALT, Color(0.68, 0.70, 0.78), 2.75)

	# Interior stone partition wall dividing outer ante-chamber from inner sanctum
	for pr: Rect2 in MapData.get_vault_partition_rects(true):
		_add_box_at_rect(root, pr, 0.0, 2.15, TEX_STONE, 0.62, Color(0.68, 0.70, 0.76))

	# Animated Iron Vault Portcullis Gate
	var gr: Rect2 = MapData.get_vault_gate_rect()
	var gate_node := Node3D.new()
	gate_node.name = "GhentVaultGate"
	gate_node.position = to_3d(gr.get_center(), 0.0)
	var gate_w: float = gr.size.x / PX_PER_M
	for bi in range(6):
		var bx: float = -gate_w * 0.42 + gate_w * 0.84 * (float(bi) / 5.0)
		var bar: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.08, 2.05, 0.10), Color(0.24, 0.26, 0.32), 0.42, Color.BLACK, 0.0, 0.74)
		bar.position = Vector3(bx, 1.02, 0.0)
		gate_node.add_child(bar)
	for ry: float in [0.45, 1.15, 1.85]:
		var rail: MeshInstance3D = HD2DLib.make_color_box(Vector3(gate_w, 0.10, 0.12), Color(0.22, 0.24, 0.30), 0.45, Color.BLACK, 0.0, 0.72)
		rail.position = Vector3(0.0, ry, 0.0)
		gate_node.add_child(rail)
	root.add_child(gate_node)
	handles["vault_gate_node"] = gate_node

	# Bronze Weight Plate & Vault Release Lever
	var plate_n: Node3D = _place_prop(root, "prop_weight_plate.png", MapData.get_vault_plate_pos(), 0.062)
	handles["vault_plate_node"] = plate_n
	var lever_n: Node3D = _place_prop(root, "prop_medieval_lever.png", MapData.get_vault_lever_pos(), 0.062)
	handles["vault_lever_node"] = lever_n

	# Secondary entry portals: East culvert grate + West breached masonry arch
	_place_prop(root, "prop_dragon_vent_grate.png", Vector2(b.end.x - 14.0, b.position.y + 402.0), 0.060, -90.0)
	_add_color_rect(root, Rect2(b.position.x - 8.0, b.position.y + 244.0, 18.0, 68.0), 0.0, 1.65, Color(0.10, 0.09, 0.12), 0.94)

	# Sanctum Pedestal + Vane's Blood-Ledger glow
	for f: Dictionary in MapData.get_wing_furniture("ghent_vault"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		if kind == "pedestal":
			_place_prop(root, "prop_stained_altar.png", fr.get_center(), 0.068)
			var ledger_book: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.46, 0.08, 0.34), Color(0.56, 0.14, 0.16), 0.72, Color(0.92, 0.44, 0.24), 0.45)
			ledger_book.position = to_3d(fr.get_center(), 0.98)
			root.add_child(ledger_book)
			var lhalo: MeshInstance3D = HD2DLib.make_soft_glow_halo(to_3d(fr.get_center(), 1.16), 0.88, Color(1.0, 0.82, 0.34), 0.36)
			root.add_child(lhalo)
			handles["vault_ledger_halo"] = lhalo
		elif kind == "rack":
			_place_prop(root, "prop_garrison_rack.png", fr.get_center(), 0.056)
		elif kind == "pillar":
			var shaft: MeshInstance3D = HD2DLib.make_textured_cylinder(0.30, 0.34, 2.55, TEX_BASALT, 0.65, 0.88)
			shaft.position = to_3d(fr.get_center(), 1.275)
			root.add_child(shaft)


static func _build_wing_st_bavo(root: Node3D, _handles: Dictionary) -> void:
	var b: Rect2 = _build_room_shell(root, "st_bavo", TEX_COBBLE, Color(0.82, 0.80, 0.84), TEX_STONE, Color(0.72, 0.70, 0.76), 3.15)
	var cx: float = b.get_center().x
	# Crimson & gold cathedral runner
	_add_color_rect(root, Rect2(cx - 42.0, b.position.y + 114.0, 84.0, b.size.y - 124.0), 0.018, 0.008, Color(0.48, 0.13, 0.16), 0.90)
	_add_color_rect(root, Rect2(cx - 42.0, b.position.y + 114.0, 4.0, b.size.y - 124.0), 0.026, 0.006, Color(0.82, 0.66, 0.26), 0.78)
	_add_color_rect(root, Rect2(cx + 38.0, b.position.y + 114.0, 4.0, b.size.y - 124.0), 0.026, 0.006, Color(0.82, 0.66, 0.26), 0.78)

	# 4 Stained-glass Gothic lancets + volumetric god-ray beams
	for wx: float in [b.position.x + 120.0, b.position.x + 250.0, b.end.x - 250.0, b.end.x - 120.0]:
		var wpos: Vector3 = to_3d(Vector2(wx, b.position.y), 1.85)
		var frame: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.80, 1.38, 0.07), Color(0.18, 0.16, 0.20), 0.85)
		frame.name = "StBavoWindowFrame"
		frame.position = wpos + Vector3(0.0, 0.0, 0.03)
		root.add_child(frame)
		var glass: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.62, 1.18, 0.04), Color(0.28, 0.56, 0.90), 0.24, Color(0.48, 0.72, 1.0), 1.55)
		glass.name = "StBavoWindowGlass"
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glass.position = wpos + Vector3(0.0, 0.0, 0.065)
		root.add_child(glass)
		var inlay: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.26, 0.62, 0.04), Color(0.95, 0.76, 0.30), 0.28, Color(0.98, 0.82, 0.34), 1.65)
		inlay.name = "StBavoWindowInlay"
		inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inlay.position = wpos + Vector3(0.0, 0.0, 0.085)
		root.add_child(inlay)
		root.add_child(HD2DLib.make_god_ray_beam(wpos + Vector3(0.20, -0.22, 1.75), 3.8, 0.76, Color(0.80, 0.90, 1.0, 0.10)))

	for f: Dictionary in MapData.get_wing_furniture("st_bavo"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		match kind:
			"altar":
				_add_box_at_rect(root, fr, 0.0, 0.96, TEX_STONE, 0.68, Color(0.86, 0.84, 0.82))
				_add_color_rect(root, Rect2(fr.position.x + 22.0, fr.position.y + 4.0, fr.size.x - 44.0, fr.size.y - 6.0), 0.30, 0.68, Color(0.58, 0.14, 0.16), 0.88)
				_add_color_rect(root, fr.grow(2.0), 0.96, 0.08, Color(0.86, 0.72, 0.34), 0.42, Color.BLACK, 0.0, 0.55)
			"pew":
				_place_prop(root, "prop_church_pew.png", fr.get_center(), 0.068)
			"pulpit":
				_place_prop(root, "prop_church_pulpit.png", fr.get_center(), 0.064)
			"confessional":
				_add_box_at_rect(root, fr, 0.0, 1.95, TEX_TIMBER, 0.78, Color(0.70, 0.54, 0.40))
				_add_color_rect(root, Rect2(fr.end.x - 4.0, fr.position.y + 12.0, 6.0, 40.0), 0.12, 1.55, Color(0.32, 0.14, 0.16), 0.90)
			"pillar":
				var shaft: MeshInstance3D = HD2DLib.make_textured_cylinder(0.34, 0.38, 2.95, TEX_STONE, 0.64, 0.86)
				shaft.position = to_3d(fr.get_center(), 1.475)
				root.add_child(shaft)


static func _build_wing_belfry(root: Node3D, handles: Dictionary) -> void:
	var b: Rect2 = _build_room_shell(root, "belfry", TEX_OAK, Color(0.82, 0.74, 0.62), TEX_STONE, Color(0.68, 0.66, 0.68), 3.05)
	# Octagonal corner stone bevel piers inside the belfry tower
	for corner: Vector2 in [
		Vector2(b.position.x + 28.0, b.position.y + 28.0),
		Vector2(b.end.x - 28.0, b.position.y + 28.0),
		Vector2(b.position.x + 28.0, b.end.y - 28.0),
		Vector2(b.end.x - 28.0, b.end.y - 28.0),
	]:
		var pier: MeshInstance3D = HD2DLib.make_textured_box(Vector3(1.15, 2.95, 1.15), TEX_STONE, 0.65, 0.88)
		pier.rotation_degrees.y = 45.0
		pier.position = to_3d(corner, 1.475)
		root.add_child(pier)

	# Massive oak bell-frame + swinging Great Bell Roland + pullable rope
	var bell_ctr: Vector2 = MapData.get_belfry_bell_rope_pos() + Vector2(0.0, -76.0)
	for sx: float in [-1.45, 1.45]:
		var post: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.34, 2.85, 0.34), TEX_TIMBER, 0.75, 0.88)
		post.name = "BelfryBellPost"
		post.position = to_3d(bell_ctr, 1.425) + Vector3(sx, 0.0, 0.0)
		root.add_child(post)
	var beam: MeshInstance3D = HD2DLib.make_textured_box(Vector3(3.45, 0.34, 0.38), TEX_TIMBER, 0.75, 0.88)
	beam.name = "BelfryBellBeam"
	beam.position = to_3d(bell_ctr, 2.72)
	root.add_child(beam)

	var bell_pivot := Node3D.new()
	bell_pivot.name = "GreatBellRolandPivot"
	bell_pivot.position = to_3d(bell_ctr, 2.55)
	var bell_crown: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.85, 0.28, 0.42), Color(0.46, 0.32, 0.20), 0.82)
	bell_crown.name = "BelfryBellCrown"
	bell_crown.position = Vector3(0.0, -0.18, 0.0)
	bell_pivot.add_child(bell_crown)
	var bell_body: MeshInstance3D = HD2DLib.make_textured_cylinder(0.42, 0.88, 1.18, TEX_STONE, 0.80, 0.42)
	bell_body.name = "BelfryBellBody"
	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.76, 0.58, 0.24)
	bronze_mat.roughness = 0.36
	bronze_mat.metallic = 0.76
	bell_body.material_override = bronze_mat
	bell_body.position = Vector3(0.0, -0.84, 0.0)
	bell_pivot.add_child(bell_body)
	root.add_child(bell_pivot)
	handles["belfry_bell_pivot"] = bell_pivot

	# Hanging pull rope down to player reach
	var rope_col: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.09, 2.35, 0.09), Color(0.80, 0.68, 0.42), 0.90)
	rope_col.name = "BelfryBellRope"
	rope_col.position = to_3d(MapData.get_belfry_bell_rope_pos(), 1.25)
	root.add_child(rope_col)

	# Grounded oak-and-iron clockwork gear housings + rotating gears along West wall
	# (fixes floating props previously at pos=(272,946) and (272,1150))
	var gears: Array[Node3D] = []
	var gear_pts: Array[Vector2] = [Vector2(b.position.x + 96.0, b.position.y + 114.0), Vector2(b.position.x + 96.0, b.position.y + 318.0)]
	for gi in range(gear_pts.size()):
		var gpos: Vector2 = gear_pts[gi]
		var housing_base: MeshInstance3D = HD2DLib.make_textured_box(Vector3(1.12, 0.24, 1.56), TEX_TIMBER, 0.78, 0.88)
		housing_base.name = "BelfryGearHousingBase_%d" % gi
		housing_base.position = to_3d(gpos, 0.12)
		root.add_child(housing_base)
		var cradle: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.62, 0.52, 1.22), TEX_OAK, 0.80, 0.88, Color(0.76, 0.64, 0.50))
		cradle.name = "BelfryGearCradle_%d" % gi
		cradle.position = to_3d(gpos, 0.44)
		root.add_child(cradle)
		for sz: float in [-0.66, 0.66]:
			var stanchion: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.24, 1.38, 0.24), TEX_TIMBER, 0.80, 0.88)
			stanchion.name = "BelfryGearStanchion_%d" % gi
			stanchion.position = to_3d(gpos, 0.69) + Vector3(0.0, 0.0, sz)
			root.add_child(stanchion)
		var axle: MeshInstance3D = HD2DLib.make_color_box(Vector3(2.40, 0.14, 0.14), Color(0.24, 0.26, 0.32), 0.44, Color.BLACK, 0.0, 0.74)
		axle.name = "BelfryGearBeamAxle_%d" % gi
		axle.position = to_3d(gpos, 1.15) + Vector3(-0.95, 0.0, 0.0)
		root.add_child(axle)

		var gnode := Node3D.new()
		gnode.name = "BelfryClockworkGear_%d" % gi
		gnode.position = to_3d(gpos, 1.15)
		var rim: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.18, 1.18, 1.18), Color(0.26, 0.28, 0.34), 0.48, Color.BLACK, 0.0, 0.74)
		rim.name = "BelfryGearRim_%d" % gi
		gnode.add_child(rim)
		var spoke: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.22, 1.38, 0.24), Color(0.34, 0.36, 0.42), 0.44, Color.BLACK, 0.0, 0.76)
		spoke.name = "BelfryGearSpokeA_%d" % gi
		gnode.add_child(spoke)
		var spoke2: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.22, 0.24, 1.38), Color(0.34, 0.36, 0.42), 0.44, Color.BLACK, 0.0, 0.76)
		spoke2.name = "BelfryGearSpokeB_%d" % gi
		gnode.add_child(spoke2)
		root.add_child(gnode)
		gears.append(gnode)
	handles["belfry_gears"] = gears

	# Brotherhood Charter Strongbox & Stone Stair Core
	var sb_pos: Vector2 = MapData.get_belfry_strongbox_pos()
	_place_prop(root, "prop_treasure_chest_closed.png", sb_pos, 0.062)
	var sb_halo: MeshInstance3D = HD2DLib.make_soft_glow_halo(to_3d(sb_pos, 0.56), 0.76, Color(1.0, 0.84, 0.34), 0.30)
	root.add_child(sb_halo)
	handles["belfry_box_halo"] = sb_halo
	_place_prop(root, "prop_crypt_stairs.png", Vector2(b.end.x - 96.0, b.position.y + 328.0), 0.064)


static func _build_wing_vleeshuis(root: Node3D, _handles: Dictionary) -> void:
	var b: Rect2 = _build_room_shell(root, "vleeshuis", TEX_OAK, Color(0.84, 0.72, 0.58), TEX_BRICK, Color(0.80, 0.66, 0.58), 2.75)

	# Overhead dark-oak ceiling beams with hanging smoked Flemish hams!
	for ry: float in [b.position.y + 118.0, b.position.y + 260.0]:
		var rafter: MeshInstance3D = HD2DLib.make_textured_box(Vector3(b.size.x / PX_PER_M, 0.22, 0.24), TEX_TIMBER, 0.78, 0.88)
		rafter.name = "VleeshuisRafterBeam"
		rafter.position = to_3d(Vector2(b.get_center().x, ry), 2.58)
		root.add_child(rafter)
		for hx: float in [-4.5, -2.2, 0.0, 2.2, 4.5]:
			var hook: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.05, 0.22, 0.05), Color(0.22, 0.24, 0.28), 0.45, Color.BLACK, 0.0, 0.76)
			hook.name = "VleeshuisRafterHook"
			hook.position = to_3d(Vector2(b.get_center().x, ry), 2.48) + Vector3(hx, 0.0, 0.0)
			root.add_child(hook)
			var ham: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.28, 0.52, 0.24), Color(0.58, 0.22, 0.18), 0.72)
			ham.name = "VleeshuisRafterHam"
			ham.position = to_3d(Vector2(b.get_center().x, ry), 2.18) + Vector3(hx, 0.0, 0.0)
			root.add_child(ham)

	for f: Dictionary in MapData.get_wing_furniture("vleeshuis"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		match kind:
			"chopping_block":
				_add_box_at_rect(root, fr, 0.0, 0.76, TEX_OAK, 0.86, Color(0.92, 0.78, 0.60))
				var meat: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.66, 0.18, 0.42), Color(0.66, 0.20, 0.20), 0.68)
				meat.position = to_3d(fr.get_center() + Vector2(-8.0, 0.0), 0.85)
				root.add_child(meat)
				var cleaver: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.32, 0.04, 0.18), Color(0.76, 0.80, 0.86), 0.34, Color.BLACK, 0.0, 0.78)
				cleaver.position = to_3d(fr.get_center() + Vector2(22.0, 4.0), 0.80)
				root.add_child(cleaver)
			"butcher_stall":
				_place_prop(root, "prop_stall_food.png", fr.get_center(), 0.068)
			"ham_rack":
				_place_prop(root, "prop_dragon_feed_rack.png", fr.get_center(), 0.068)


static func _build_wing_foundry(root: Node3D, handles: Dictionary) -> void:
	var _b: Rect2 = _build_room_shell(root, "foundry", TEX_COBBLE, Color(0.62, 0.58, 0.56), TEX_BRICK, Color(0.74, 0.60, 0.52), 2.75)
	for f: Dictionary in MapData.get_wing_furniture("foundry"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		match kind:
			"blast_furnace":
				_place_prop(root, "prop_brick_bread_oven.png", fr.get_center(), 0.088, 0.0, 1.2)
				var fglow: MeshInstance3D = HD2DLib.make_soft_glow_halo(to_3d(fr.get_center() + Vector2(0.0, 26.0), 0.76), 1.65, Color(1.0, 0.44, 0.12), 0.44)
				root.add_child(fglow)
				handles["foundry_furnace_halo"] = fglow
			"anvil":
				_add_box_at_rect(root, Rect2(fr.position + Vector2(8.0, 8.0), Vector2(36.0, 26.0)), 0.0, 0.44, TEX_TIMBER, 0.85, Color(0.74, 0.58, 0.44))
				var anvil_top: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.84, 0.28, 0.38), Color(0.24, 0.25, 0.30), 0.42, Color.BLACK, 0.0, 0.76)
				anvil_top.position = to_3d(fr.get_center(), 0.58)
				root.add_child(anvil_top)
			"trough":
				_place_prop(root, "prop_water_trough.png", fr.get_center(), 0.064)
			"workbench":
				_add_box_at_rect(root, fr, 0.0, 0.68, TEX_TIMBER, 0.80, Color(0.80, 0.66, 0.50))
				_add_box_at_rect(root, fr.grow(2.0), 0.68, 0.08, TEX_OAK, 0.84, Color(0.92, 0.80, 0.62))
			"rack":
				_place_prop(root, "prop_garrison_rack.png", fr.get_center(), 0.062)
			"coal_pile":
				_place_prop(root, "prop_mason_yard.png", fr.get_center(), 0.064)


static func _build_wing_beguinage(root: Node3D, handles: Dictionary) -> void:
	var _b: Rect2 = _build_room_shell(root, "beguinage", TEX_OAK, Color(0.94, 0.90, 0.82), TEX_STONE, Color(0.92, 0.90, 0.86), 2.55)
	# Hidden cellar culvert grate in NE corner
	var cp: Vector2 = MapData.get_beguinage_culvert_pos()
	_place_prop(root, "prop_dragon_vent_grate.png", cp, 0.056)
	var chalo: MeshInstance3D = HD2DLib.make_soft_glow_halo(to_3d(cp, 0.42), 0.68, Color(0.54, 0.94, 0.78), 0.28)
	root.add_child(chalo)
	handles["beguinage_culvert_halo"] = chalo

	for f: Dictionary in MapData.get_wing_furniture("beguinage"):
		var fr: Rect2 = Rect2(f["rect"])
		var kind: String = String(f["kind"])
		match kind:
			"cot":
				_place_prop(root, "prop_bed.png", fr.get_center(), 0.068)
			"herb_shelf":
				_place_prop(root, "prop_library_shelf.png", fr.get_center(), 0.064)
			"cauldron":
				_place_prop(root, "prop_herb_cauldron.png", fr.get_center(), 0.062, 0.0, 0.45)
				root.add_child(HD2DLib.make_soft_glow_halo(to_3d(fr.get_center(), 0.66), 0.86, Color(0.50, 0.94, 0.66), 0.30))
			"drying_rack":
				_place_prop(root, "prop_drying_herbs.png", fr.get_center(), 0.062)
			"chapel_altar":
				_place_prop(root, "prop_archive_desk.png", fr.get_center(), 0.062)
