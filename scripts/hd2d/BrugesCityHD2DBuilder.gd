extends RefCounted

## Procedural 3D diorama builder for the Walled City of Bruges (`bruges_city`).
## Converts the 2880x2160 medieval Flemish city into a multi-level Octopath-style
## HD-2D miniature with sunken Reien canals & outer moat, stone bridges, curtain
## walls & 3D arched gatehouses, stepped-gable Flemish houses, Belfry, Cathedral,
## De Burg Keep, Beguinage, Grote Markt fountain & bread oven, and 6 praam barges.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const BrugesCityMapDataScript := preload("res://scripts/regions/BrugesCityMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1440.0, 1080.0)
const WATER_Y := -0.82

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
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


static func ground_y_at(p2d: Vector2) -> float:
	for br: Dictionary in BrugesCityMapDataScript.get_bridge_placements():
		if Rect2(br["walk"]).has_point(p2d):
			return 0.08
	for c: Rect2 in BrugesCityMapDataScript.get_canal_rects():
		if c.has_point(p2d):
			return WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.24, 0.38, 0.60),
		Color(0.62, 0.68, 0.76),
		Color(0.46, 0.50, 0.56),
		1.04,
		Color(1.0, 0.94, 0.84),
		0.0024
	)

	_build_ground_and_canals(root)
	_build_bridges_and_winches(root, assets_ref)
	_build_fortifications(root)
	_build_city_buildings(root)
	_build_landmarks_and_props(root, region_ref, assets_ref, handles)
	_build_canal_barges(root, handles)
	return handles


static func _add_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = maxf(0.05, rect.size.x / PX_PER_M)
	var d: float = maxf(0.05, rect.size.y / PX_PER_M)
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_ground_and_canals(root: Node3D) -> void:
	# Deep canal & moat peat seabed extending across surrounding countryside
	_add_slab(root, Rect2(-1800, -1500, 6480, 5160), -1.65, 0.40, TEX_PEAT, 0.45, Color(0.34, 0.40, 0.44))

	# Broad Flanders countryside meadows surrounding the outer moat (no dark box void edges)
	_add_slab(root, Rect2(-1800, -1500, 6480, 1500), -0.02, 1.65, TEX_MOSS, 0.46, Color(0.84, 0.90, 0.78))
	_add_slab(root, Rect2(-1800, 2160, 6480, 1500), -0.02, 1.65, TEX_MOSS, 0.46, Color(0.84, 0.90, 0.78))
	_add_slab(root, Rect2(-1800, 0, 1800, 2160), -0.02, 1.65, TEX_MOSS, 0.46, Color(0.84, 0.90, 0.78))
	_add_slab(root, Rect2(2880, 0, 1800, 2160), -0.02, 1.65, TEX_MOSS, 0.46, Color(0.84, 0.90, 0.78))

	# Paved Flemish cobblestone interior split cleanly around the inner Reien canals
	var west_quad := Rect2(72, 72, 848, 1976)
	var ne_quad := Rect2(1016, 72, 1792, 748)
	var se_quad := Rect2(1016, 916, 1792, 1132)
	for quad: Rect2 in [west_quad, ne_quad, se_quad]:
		_add_slab(root, quad, 0.0, 1.68, TEX_FLEMISH_COBBLE, 0.56)

	var canal_rects := BrugesCityMapDataScript.get_canal_rects()
	var bridge_rects: Array = []
	for br: Dictionary in BrugesCityMapDataScript.get_bridge_placements():
		bridge_rects.append(br["rect"])
	var canal_and_bridge_rects: Array = []
	canal_and_bridge_rects.append_array(canal_rects)
	canal_and_bridge_rects.append_array(bridge_rects)

	# Stone quay embankment rims lining the canals (disjoint at corners & bridge crossings)
	var quay_rims: Array[Rect2] = [
		Rect2(912, 72, 8, 1976),
		Rect2(1016, 72, 8, 748),
		Rect2(1016, 916, 8, 1132),
		Rect2(1016, 812, 1792, 8),
		Rect2(1016, 916, 1792, 8),
	]
	var clean_rims := MeshBatcher.make_disjoint_rects(quay_rims, canal_and_bridge_rects)
	for qr: Rect2 in clean_rims:
		_add_slab(root, qr, 0.025, 1.70, TEX_STONE, 0.65, Color(0.88, 0.88, 0.92))

	# Animated shader water planes for outer moat & inner Reien canals
	for c: Rect2 in canal_rects:
		var water := HD2DLib.make_water_plane(
			Vector2(c.size.x / PX_PER_M, c.size.y / PX_PER_M),
			Color(0.04, 0.13, 0.20),
			Color(0.10, 0.26, 0.36),
			Color(0.34, 0.58, 0.68)
		)
		water.position = to_3d(c.get_center(), WATER_Y)
		root.add_child(water)

	# Disjoint flush ground overlays at y_top = 0.018 (below y_lift = 0.034 contact shadows)
	var overlay_blockers: Array = []
	overlay_blockers.append_array(canal_and_bridge_rects)
	overlay_blockers.append_array(clean_rims)

	var apron_rects: Array = []
	for pl: Dictionary in BrugesCityMapDataScript.get_plaza_placements():
		if String(pl.get("style", "")) == "quay":
			var pr: Rect2 = pl["rect"]
			apron_rects.append(Rect2(pr.end.x - 42.0, pr.position.y, 42.0, pr.size.y))
	var clean_aprons := MeshBatcher.make_disjoint_rects(apron_rects, overlay_blockers)
	for ar: Rect2 in clean_aprons:
		_add_slab(root, ar, 0.018, 0.036, TEX_OAK, 0.68)
	overlay_blockers.append_array(clean_aprons)

	var clean_lawns := MeshBatcher.make_disjoint_rects(BrugesCityMapDataScript.get_garden_lawns(), overlay_blockers)
	for lawn: Rect2 in clean_lawns:
		_add_slab(root, lawn, 0.018, 0.036, TEX_MOSS, 0.52, Color(0.92, 0.98, 0.86))
	overlay_blockers.append_array(clean_lawns)

	for pl: Dictionary in BrugesCityMapDataScript.get_plaza_placements():
		var pr: Rect2 = pl["rect"]
		var style: String = String(pl.get("style", "cobble"))
		var clean_pl := MeshBatcher.make_disjoint_rects([pr], overlay_blockers)
		for seg: Rect2 in clean_pl:
			if style == "flagstone":
				_add_slab(root, seg, 0.018, 0.036, TEX_STONE, 0.54, Color(0.90, 0.90, 0.94))
			elif style == "quay":
				_add_slab(root, seg, 0.018, 0.036, TEX_FLEMISH_COBBLE, 0.58)
			else:
				_add_slab(root, seg, 0.018, 0.036, TEX_FLEMISH_COBBLE, 0.60, Color(1.06, 1.02, 0.96))
		overlay_blockers.append_array(clean_pl)

	var clean_roads := MeshBatcher.make_disjoint_rects(BrugesCityMapDataScript.get_road_network(), overlay_blockers)
	for rd: Rect2 in clean_roads:
		_add_slab(root, rd, 0.018, 0.036, TEX_HARBOR_COBBLE, 0.60, Color(0.95, 0.94, 0.92))

	# Distant treeline horizon silhouettes ringing North, South, West & East plains
	var hor_tex := HD2DLib.load_png(TEX_HORIZON, false)
	for seg_x: float in [-42.0, -14.0, 14.0, 42.0]:
		for z_edge: float in [-58.0, 58.0]:
			var card := Sprite3D.new()
			card.texture = hor_tex
			card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			card.pixel_size = 0.14
			card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			card.modulate = Color(0.72, 0.78, 0.86, 1.0)
			card.position = Vector3(seg_x, 3.6, z_edge)
			if z_edge > 0.0:
				card.rotation_degrees.y = 180.0
			root.add_child(card)
	for seg_z: float in [-28.0, 0.0, 28.0]:
		for x_edge: float in [-66.0, 66.0]:
			var scard := Sprite3D.new()
			scard.texture = hor_tex
			scard.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			scard.pixel_size = 0.14
			scard.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			scard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			scard.modulate = Color(0.72, 0.78, 0.86, 1.0)
			scard.position = Vector3(x_edge, 3.6, seg_z)
			scard.rotation_degrees.y = 90.0 if x_edge < 0.0 else -90.0
			root.add_child(scard)


static func _build_bridges_and_winches(root: Node3D, assets_ref) -> void:
	for br: Dictionary in BrugesCityMapDataScript.get_bridge_placements():
		var r: Rect2 = br["rect"]
		var horiz: bool = r.size.x > r.size.y
		# Main stone bridge deck at y = 0.08
		_add_slab(root, r, 0.08, 0.28, TEX_STONE, 0.72, Color(0.96, 0.95, 0.92))
		# Low stone parapets on the two non-walk sides
		if horiz:
			_add_slab(root, Rect2(r.position.x, r.position.y, r.size.x, 8.0), 0.34, 0.26, TEX_STONE, 0.80)
			_add_slab(root, Rect2(r.position.x, r.end.y - 8.0, r.size.x, 8.0), 0.34, 0.26, TEX_STONE, 0.80)
		else:
			_add_slab(root, Rect2(r.position.x, r.position.y, 8.0, r.size.y), 0.34, 0.26, TEX_STONE, 0.80)
			_add_slab(root, Rect2(r.end.x - 8.0, r.position.y, 8.0, r.size.y), 0.34, 0.26, TEX_STONE, 0.80)

	for pr: Dictionary in BrugesCityMapDataScript.get_winch_pairs():
		for key: String in ["west", "east"]:
			var pt: Vector2 = Vector2(pr[key])
			var spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_winch_post.png"), "prop_winch_post.png", 0.050)
			spr.position = to_3d(pt, ground_y_at(pt))
			root.add_child(spr)


static func _build_fortifications(root: Node3D) -> void:
	var non_wall_rects: Array = []
	var wall_rects_std: Array = []
	var wall_rects_beg: Array = []

	for w: Dictionary in BrugesCityMapDataScript.get_castle_walls():
		var kind: String = String(w["kind"])
		var r: Rect2 = w["rect"]
		var is_beguinage: bool = r.position.x >= 2040.0 and r.position.y >= 1070.0
		var wall_tex: String = TEX_BRICK if is_beguinage else TEX_STONE

		match kind:
			"wall":
				if is_beguinage:
					wall_rects_beg.append(r)
				else:
					wall_rects_std.append(r)

			"tower_round":
				non_wall_rects.append(r)
				var rad: float = maxf(r.size.x, r.size.y) / (PX_PER_M * 2.0)
				var cyl := HD2DLib.make_textured_cylinder(rad, rad * 1.06, 3.6, TEX_STONE, 0.68, 0.88)
				cyl.position = to_3d(r.get_center(), 1.8)
				root.add_child(cyl)
				var roof := HD2DLib.make_textured_cylinder(0.12, rad * 1.15, 1.35, TEX_SLATE_ROOF, 0.72, 0.84)
				roof.position = to_3d(r.get_center(), 4.275)
				root.add_child(roof)

			"tower_square":
				non_wall_rects.append(r)
				var tw: float = r.size.x / PX_PER_M
				var td: float = r.size.y / PX_PER_M
				var sq := HD2DLib.make_textured_box(Vector3(tw, 3.5, td), TEX_STONE, 0.68, 0.88)
				sq.position = to_3d(r.get_center(), 1.75)
				root.add_child(sq)
				var cap := HD2DLib.make_textured_box(Vector3(tw + 0.16, 0.65, td + 0.16), TEX_SLATE_ROOF, 0.72, 0.84)
				cap.position = to_3d(r.get_center(), 3.825)
				root.add_child(cap)

			"gatehouse", "watergate":
				non_wall_rects.append(r)
				_build_3d_arch_gate(root, r, kind, wall_tex)

	var clean_std := MeshBatcher.make_disjoint_rects(wall_rects_std, non_wall_rects)
	for wr: Rect2 in clean_std:
		var ww: float = wr.size.x / PX_PER_M
		var wd: float = wr.size.y / PX_PER_M
		var wm := HD2DLib.make_textured_box(Vector3(ww, 2.45, wd), TEX_STONE, 0.65, 0.88)
		wm.position = to_3d(wr.get_center(), 1.225)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.18, wd), TEX_STONE, 0.78, 0.90)
		coping.position = to_3d(wr.get_center(), 2.54)
		root.add_child(coping)

	var beg_blockers: Array = []
	beg_blockers.append_array(non_wall_rects)
	beg_blockers.append_array(clean_std)
	var clean_beg := MeshBatcher.make_disjoint_rects(wall_rects_beg, beg_blockers)
	for wr: Rect2 in clean_beg:
		var ww: float = wr.size.x / PX_PER_M
		var wd: float = wr.size.y / PX_PER_M
		var wm := HD2DLib.make_textured_box(Vector3(ww, 1.85, wd), TEX_BRICK, 0.65, 0.88)
		wm.position = to_3d(wr.get_center(), 0.925)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.18, wd), TEX_STONE, 0.78, 0.90)
		coping.position = to_3d(wr.get_center(), 1.94)
		root.add_child(coping)


static func _build_3d_arch_gate(root: Node3D, r: Rect2, kind: String, wall_tex: String) -> void:
	var horiz: bool = r.size.x >= r.size.y
	var pier_h: float = 3.10 if kind == "gatehouse" else 2.80
	var span_w: float = r.size.x / PX_PER_M
	var span_d: float = r.size.y / PX_PER_M
	var c3: Vector3 = to_3d(r.get_center(), 0.0)

	if horiz:
		var pier_w: float = maxf(16.0, roundf(r.size.x * 0.28)) / PX_PER_M
		for sx: float in [-span_w * 0.5 + pier_w * 0.5, span_w * 0.5 - pier_w * 0.5]:
			var pier := HD2DLib.make_textured_box(Vector3(pier_w, pier_h, span_d), wall_tex, 0.70, 0.88)
			pier.position = c3 + Vector3(sx, pier_h * 0.5, 0.0)
			root.add_child(pier)
			var cap := HD2DLib.make_textured_box(Vector3(pier_w + 0.14, 0.42, span_d + 0.14), TEX_SLATE_ROOF, 0.75, 0.84)
			cap.position = c3 + Vector3(sx, pier_h + 0.21, 0.0)
			root.add_child(cap)

		var arch_w: float = maxf(0.5, span_w - pier_w * 2.0 + 0.12)
		var bridge := HD2DLib.make_textured_box(Vector3(arch_w, 0.88, span_d * 0.92), wall_tex, 0.72, 0.88)
		bridge.position = c3 + Vector3(0.0, pier_h - 0.44, 0.0)
		root.add_child(bridge)
		var roof := HD2DLib.make_textured_box(Vector3(arch_w + 0.16, 0.36, span_d + 0.08), TEX_SLATE_ROOF, 0.75, 0.84)
		roof.position = c3 + Vector3(0.0, pier_h + 0.18, 0.0)
		root.add_child(roof)
		var keystone := HD2DLib.make_textured_box(Vector3(0.36, 0.32, span_d + 0.06), TEX_STONE, 0.80, 0.90)
		keystone.position = c3 + Vector3(0.0, pier_h - 0.84, 0.0)
		root.add_child(keystone)
		for bi: float in [-0.42, 0.0, 0.42]:
			var bar := HD2DLib.make_color_box(Vector3(0.06, 0.42, 0.06), Color(0.16, 0.17, 0.20), 0.52, Color.BLACK, 0.0, 0.55)
			bar.position = c3 + Vector3(bi, pier_h - 1.05, 0.0)
			root.add_child(bar)
	else:
		var pier_d: float = maxf(16.0, roundf(r.size.y * 0.28)) / PX_PER_M
		for sz: float in [-span_d * 0.5 + pier_d * 0.5, span_d * 0.5 - pier_d * 0.5]:
			var pier := HD2DLib.make_textured_box(Vector3(span_w, pier_h, pier_d), wall_tex, 0.70, 0.88)
			pier.position = c3 + Vector3(0.0, pier_h * 0.5, sz)
			root.add_child(pier)
			var cap := HD2DLib.make_textured_box(Vector3(span_w + 0.14, 0.42, pier_d + 0.14), TEX_SLATE_ROOF, 0.75, 0.84)
			cap.position = c3 + Vector3(0.0, pier_h + 0.21, sz)
			root.add_child(cap)

		var arch_d: float = maxf(0.5, span_d - pier_d * 2.0 + 0.12)
		var bridge := HD2DLib.make_textured_box(Vector3(span_w * 0.92, 0.88, arch_d), wall_tex, 0.72, 0.88)
		bridge.position = c3 + Vector3(0.0, pier_h - 0.44, 0.0)
		root.add_child(bridge)
		var roof := HD2DLib.make_textured_box(Vector3(span_w + 0.08, 0.36, arch_d + 0.16), TEX_SLATE_ROOF, 0.75, 0.84)
		roof.position = c3 + Vector3(0.0, pier_h + 0.18, 0.0)
		root.add_child(roof)
		var keystone := HD2DLib.make_textured_box(Vector3(span_w + 0.06, 0.32, 0.36), TEX_STONE, 0.80, 0.90)
		keystone.position = c3 + Vector3(0.0, pier_h - 0.84, 0.0)
		root.add_child(keystone)
		for bi: float in [-0.42, 0.0, 0.42]:
			var bar := HD2DLib.make_color_box(Vector3(0.06, 0.42, 0.06), Color(0.16, 0.17, 0.20), 0.52, Color.BLACK, 0.0, 0.55)
			bar.position = c3 + Vector3(0.0, pier_h - 1.05, bi)
			root.add_child(bar)


static func _add_glowing_window(parent: Node3D, wall_pos: Vector3, win_sz: Vector2, emit_col: Color, energy: float = 1.85) -> void:
	var frame := HD2DLib.make_color_box(Vector3(win_sz.x + 0.12, win_sz.y + 0.12, 0.04), Color(0.18, 0.12, 0.08), 0.86)
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.020)
	parent.add_child(frame)

	var glass := HD2DLib.make_color_box(Vector3(win_sz.x, win_sz.y, 0.028), emit_col.darkened(0.22), 0.28, emit_col, energy, 0.05)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.056)
	parent.add_child(glass)

	var v_bar := HD2DLib.make_color_box(Vector3(0.045, win_sz.y + 0.03, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	v_bar.position = wall_pos + Vector3(0.0, 0.0, 0.082)
	parent.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.03, 0.045, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	h_bar.position = wall_pos + Vector3(0.0, 0.0, 0.106)
	parent.add_child(h_bar)


static func _build_stepped_gable(
	parent: Node3D,
	rect: Rect2,
	wall_h: float,
	roof_h: float,
	wall_tex: String,
	roof_tex: String,
	half_timber_upper: bool = false,
	window_emissive: Color = Color(1.0, 0.74, 0.34)
) -> Node3D:
	# Align 3D mass to exact walkable collider footprint so streets stay wide & airy
	var foot := Rect2(
		rect.position.x + 12.0,
		rect.position.y + rect.size.y * 0.34,
		maxf(48.0, rect.size.x - 24.0),
		maxf(44.0, rect.size.y * 0.62)
	)
	var b := Node3D.new()
	b.position = to_3d(foot.get_center(), 0.0)
	parent.add_child(b)

	var w: float = foot.size.x / PX_PER_M
	var d: float = foot.size.y / PX_PER_M

	var plinth_h := 0.28
	var plinth := HD2DLib.make_textured_box(Vector3(w + 0.08, plinth_h, d + 0.08), TEX_STONE, 0.75, 0.92)
	plinth.position = Vector3(0.0, plinth_h * 0.5, 0.0)
	b.add_child(plinth)

	var body_h := maxf(0.4, wall_h - plinth_h)
	if half_timber_upper and wall_h >= 2.1:
		var low_h := body_h * 0.52
		var up_h := body_h * 0.48
		var lower := HD2DLib.make_textured_box(Vector3(w, low_h, d), TEX_BRICK, 0.65, 0.88)
		lower.position = Vector3(0.0, plinth_h + low_h * 0.5, 0.0)
		b.add_child(lower)
		var upper := HD2DLib.make_textured_box(Vector3(w + 0.08, up_h, d + 0.08), TEX_PLASTER, 0.62, 0.85)
		upper.position = Vector3(0.0, plinth_h + low_h + up_h * 0.5, 0.0)
		b.add_child(upper)
	else:
		var walls := HD2DLib.make_textured_box(Vector3(w, body_h, d), wall_tex, 0.62, 0.88)
		walls.position = Vector3(0.0, plinth_h + body_h * 0.5, 0.0)
		b.add_child(walls)

	var tiers := 5
	var tier_h := roof_h / float(tiers)
	for ti in range(tiers):
		var frac := float(ti) / float(tiers)
		var span_z := (d + 0.18) * (1.0 - frac * 0.84)
		var slab := HD2DLib.make_textured_box(Vector3(maxf(0.4, w - 0.06), tier_h, maxf(0.28, span_z)), roof_tex, 0.68, 0.84)
		slab.position = Vector3(0.0, wall_h + (float(ti) + 0.5) * tier_h, 0.0)
		b.add_child(slab)

	var step_h := roof_h / 4.0
	for gx: float in [-w * 0.5 - 0.01, w * 0.5 + 0.01]:
		for si in range(4):
			var sw := d * (0.86 - float(si) * 0.20)
			var step_m := HD2DLib.make_textured_box(Vector3(0.18, step_h, maxf(0.28, sw)), TEX_BRICK, 0.75, 0.88)
			step_m.position = Vector3(gx, wall_h + (float(si) + 0.5) * step_h, 0.0)
			b.add_child(step_m)

	var door_f := HD2DLib.make_textured_box(Vector3(0.84, 1.50, 0.08), TEX_TIMBER, 0.85, 0.86)
	door_f.position = Vector3(0.0, 0.75, d * 0.5 + 0.045)
	b.add_child(door_f)

	var win_count := clampi(int(round(w / 1.85)), 2, 5)
	for wi in range(win_count):
		var wx := -w * 0.36 + (w * 0.72) * (float(wi) / maxf(1.0, float(win_count - 1)))
		if absf(wx) < 0.72 and win_count > 2:
			continue
		_add_glowing_window(b, Vector3(wx, wall_h * 0.58, d * 0.5 + 0.042), Vector2(0.50, 0.68), window_emissive)

	return b


static func _build_city_buildings(root: Node3D) -> void:
	for b: Dictionary in BrugesCityMapDataScript.get_city_buildings():
		var tname: String = String(b["tex"])
		var r: Rect2 = b["rect"]
		match tname:
			"bldg_bruges_belfry.png":
				var hall := _build_stepped_gable(root, r, 3.0, 1.4, TEX_BRICK, TEX_SLATE_ROOF, false, Color(1.0, 0.78, 0.38))
				var tower := HD2DLib.make_textured_box(Vector3(2.55, 5.2, 2.55), TEX_BRICK, 0.65, 0.88)
				tower.position = Vector3(0.0, 5.2, -0.25)
				hall.add_child(tower)
				var lantern := HD2DLib.make_textured_box(Vector3(1.85, 1.9, 1.85), TEX_STONE, 0.72, 0.88)
				lantern.position = Vector3(0.0, 8.75, -0.25)
				hall.add_child(lantern)
				var crown := HD2DLib.make_textured_cylinder(0.18, 1.25, 1.55, TEX_SLATE_ROOF, 0.75, 0.84)
				crown.position = Vector3(0.0, 10.45, -0.25)
				hall.add_child(crown)
				_add_glowing_window(hall, Vector3(0.0, 6.4, 1.04), Vector2(0.85, 0.85), Color(1.0, 0.84, 0.42), 2.2)

			"bldg_bruges_cathedral.png":
				var cath := _build_stepped_gable(root, r, 3.3, 1.85, TEX_STONE, TEX_SLATE_ROOF, false, Color(1.0, 0.76, 0.38))
				var spire_base := HD2DLib.make_textured_box(Vector3(2.2, 4.0, 2.2), TEX_STONE, 0.68, 0.88)
				spire_base.position = Vector3(0.0, 5.2, -0.45)
				cath.add_child(spire_base)
				var spire := HD2DLib.make_textured_cylinder(0.10, 1.15, 3.2, TEX_SLATE_ROOF, 0.72, 0.84)
				spire.position = Vector3(0.0, 8.8, -0.45)
				cath.add_child(spire)
				var cath_d: float = maxf(44.0, r.size.y * 0.62) / PX_PER_M
				_add_glowing_window(cath, Vector3(0.0, 2.15, cath_d * 0.5), Vector2(1.25, 1.65), Color(0.98, 0.56, 0.28), 2.3)

			"bldg_bruges_keep.png":
				var keep := _build_stepped_gable(root, r, 3.3, 1.45, TEX_STONE, TEX_SLATE_ROOF, false, Color(1.0, 0.72, 0.32))
				var kw: float = maxf(48.0, r.size.x - 24.0) / PX_PER_M
				var kd: float = maxf(44.0, r.size.y * 0.62) / PX_PER_M
				for kx: float in [-kw * 0.46, kw * 0.46]:
					var turret := HD2DLib.make_textured_cylinder(0.45, 0.50, 4.2, TEX_STONE, 0.72, 0.88)
					turret.position = Vector3(kx, 2.1, kd * 0.42)
					keep.add_child(turret)
					var tcap := HD2DLib.make_textured_cylinder(0.08, 0.55, 0.95, TEX_SLATE_ROOF, 0.75, 0.84)
					tcap.position = Vector3(kx, 4.65, kd * 0.42)
					keep.add_child(tcap)

			"bldg_beguinage_court.png":
				var beg := _build_stepped_gable(root, r, 2.55, 1.75, TEX_BRICK, TEX_SLATE_ROOF, true, Color(1.0, 0.78, 0.40))
				var cote := HD2DLib.make_textured_box(Vector3(0.65, 1.15, 0.65), TEX_STONE, 0.75, 0.88)
				cote.position = Vector3(0.0, 4.6, 0.0)
				beg.add_child(cote)

			_:
				var is_timber: bool = tname in ["city_tavern_6a.png", "city_bakery_5a.png", "city_cottage_4c.png", "city_house_4b.png"]
				var is_slate: bool = tname in ["city_guild_7b.png", "city_manor_7a.png", "building_ropewalk.png"]
				var wall_t: String = TEX_PLASTER if tname == "city_cottage_4c.png" else TEX_BRICK
				var roof_t: String = TEX_SLATE_ROOF if is_slate else TEX_CLAY_ROOF
				var wh: float = 2.40 if tname in ["city_guild_7b.png", "city_manor_7a.png", "city_garrison_7c.png"] else 1.95
				var rh: float = 1.28 if wh > 2.2 else 1.04
				_build_stepped_gable(root, r, wh, rh, wall_t, roof_t, is_timber)


static func _build_landmarks_and_props(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	# 1. Grote Markt Sculpted 3D Stone Fountain
	var fpos: Vector2 = BrugesCityMapDataScript.FOUNTAIN_POS
	var f_basin := HD2DLib.make_textured_cylinder(1.02, 1.08, 0.44, TEX_STONE, 0.78, 0.88)
	f_basin.position = to_3d(fpos, 0.22)
	root.add_child(f_basin)

	var f_water_mesh := CylinderMesh.new()
	f_water_mesh.top_radius = 0.86
	f_water_mesh.bottom_radius = 0.86
	f_water_mesh.height = 0.08
	f_water_mesh.radial_segments = 16
	var f_water_mat := StandardMaterial3D.new()
	f_water_mat.albedo_color = Color(0.18, 0.48, 0.64)
	f_water_mat.roughness = 0.16
	f_water_mat.emission_enabled = true
	f_water_mat.emission = Color(0.10, 0.30, 0.44)
	f_water_mat.emission_energy_multiplier = 0.38
	var f_water_mi := MeshInstance3D.new()
	f_water_mi.mesh = f_water_mesh
	f_water_mi.material_override = f_water_mat
	f_water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f_water_mi.position = to_3d(fpos, 0.41)
	root.add_child(f_water_mi)

	var f_shaft := HD2DLib.make_textured_cylinder(0.22, 0.30, 0.68, TEX_STONE, 0.76, 0.88)
	f_shaft.position = to_3d(fpos, 0.62)
	root.add_child(f_shaft)
	var f_bowl := HD2DLib.make_textured_cylinder(0.46, 0.20, 0.18, TEX_STONE, 0.78, 0.88)
	f_bowl.position = to_3d(fpos, 0.98)
	root.add_child(f_bowl)
	var f_finial := HD2DLib.make_textured_cylinder(0.07, 0.14, 0.36, TEX_STONE, 0.78, 0.88)
	f_finial.position = to_3d(fpos, 1.24)
	root.add_child(f_finial)

	var f_center3 := to_3d(fpos, 0.0)
	var jet_specs: Array = [
		[Vector3(0.28, 0.72, 0.0), Vector3(0.0, 0.0, 0.52)],
		[Vector3(-0.28, 0.72, 0.0), Vector3(0.0, 0.0, -0.52)],
		[Vector3(0.0, 0.72, 0.28), Vector3(-0.52, 0.0, 0.0)],
		[Vector3(0.0, 0.72, -0.28), Vector3(0.52, 0.0, 0.0)],
	]
	for js in jet_specs:
		var jet := HD2DLib.make_color_box(Vector3(0.05, 0.44, 0.05), Color(0.62, 0.88, 0.98), 0.18, Color(0.46, 0.80, 0.96), 0.45)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.position = f_center3 + Vector3(js[0])
		jet.rotation = Vector3(js[1])
		root.add_child(jet)

	# 2. Grote Markt Outdoor Bread Oven (recessed glowing firebox — no floating light orb)
	var oven_pos: Vector2 = region_ref.GROTE_MARKT_OVEN_POS if region_ref != null else Vector2(1048, 1132)
	var oven_base := HD2DLib.make_textured_box(Vector3(1.10, 0.74, 0.92), TEX_STONE, 0.85, 0.90)
	oven_base.position = to_3d(oven_pos, 0.37)
	root.add_child(oven_base)
	var oven_dome := HD2DLib.make_textured_cylinder(0.34, 0.48, 0.64, TEX_BRICK, 0.85, 0.88)
	oven_dome.position = to_3d(oven_pos, 1.02)
	root.add_child(oven_dome)
	var oven_frame := HD2DLib.make_color_box(Vector3(0.42, 0.36, 0.06), Color(0.14, 0.11, 0.10), 0.92)
	oven_frame.position = to_3d(oven_pos, 0.42) + Vector3(0.0, 0.0, 0.46)
	root.add_child(oven_frame)
	var oven_embers_inset := HD2DLib.make_color_box(Vector3(0.30, 0.24, 0.04), Color(0.95, 0.38, 0.08), 0.35, Color(1.0, 0.46, 0.12), 2.4)
	oven_embers_inset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	oven_embers_inset.position = to_3d(oven_pos, 0.40) + Vector3(0.0, 0.0, 0.48)
	root.add_child(oven_embers_inset)
	handles["oven_glow_pos"] = to_3d(oven_pos, 0.56) + Vector3(0.0, 0.0, 0.72)

	# 3. Street & Garden Props
	for pr: Dictionary in BrugesCityMapDataScript.get_prop_placements():
		var tname: String = String(pr["tex"])
		if tname == "prop_brick_bread_oven.png":
			continue
		var p2: Vector2 = Rect2(pr["rect"]).get_center()
		var ps: float = 0.062 if tname == "prop_pine_tree.png" else 0.050
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, ps)
		pspr.position = to_3d(p2, ground_y_at(p2))
		root.add_child(pspr)

	# 4. Chimney Smoke Plumes (amount = 8 for GL smoothness)
	for cp: Vector2 in BrugesCityMapDataScript.get_chimney_positions():
		var smk := HD2DLib.make_smoke_particles(Vector3(0.20, 0.14, 0.20), 8)
		smk.position = to_3d(cp, 3.85)
		root.add_child(smk)

	# 5. 22 City Lantern Posts + glass-aligned soft additive halos for 6-slot light pooler
	var lpts: Array = region_ref.lantern_positions if region_ref != null else []
	var lspecs: Array = []
	for li in range(lpts.size()):
		var lp: Vector2 = Vector2(lpts[li])
		var gy_l := ground_y_at(lp)
		var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_lantern.png"), "prop_lantern.png", 0.048, true, 0.22)
		lspr.position = to_3d(lp, gy_l)
		root.add_child(lspr)
		var flame_y := gy_l + 17.0 * 0.048
		var halo := HD2DLib.make_soft_glow_halo(to_3d(lp, flame_y), 0.46, Color(1.0, 0.76, 0.34), 0.28)
		root.add_child(halo)
		lspecs.append({
			"pos": to_3d(lp, flame_y + 0.06),
			"bulb": halo,
			"color": Color(1.0, 0.78, 0.38),
			"energy": 2.45,
			"range": 10.8,
			"attenuation": 1.50,
			"flicker_phase": float(li) * 1.15,
			"flicker_amp": 0.07,
		})
	handles["lantern_specs"] = lspecs


static func _build_canal_barges(root: Node3D, handles: Dictionary) -> void:
	var barge_nodes: Array[Node3D] = []
	for bt: Dictionary in BrugesCityMapDataScript.get_canal_boats():
		var r: Rect2 = bt["rect"]
		var has_cargo: bool = bool(bt.get("cargo", false))
		var bw: float = r.size.x / PX_PER_M
		var bd: float = r.size.y / PX_PER_M

		var b_node := Node3D.new()
		b_node.position = to_3d(r.get_center(), WATER_Y + 0.08)
		root.add_child(b_node)

		var hull := HD2DLib.make_textured_box(Vector3(bw, 0.32, bd), TEX_TIMBER, 0.72, 0.86)
		hull.position = Vector3(0.0, 0.12, 0.0)
		b_node.add_child(hull)

		var deck := HD2DLib.make_textured_box(Vector3(bw * 0.86, 0.08, bd * 0.88), TEX_OAK, 0.78, 0.84)
		deck.position = Vector3(0.0, 0.30, 0.0)
		b_node.add_child(deck)

		if has_cargo:
			var crate := HD2DLib.make_textured_box(Vector3(minf(bw, bd) * 0.46, 0.34, minf(bw, bd) * 0.46), TEX_OAK, 0.85, 0.88)
			crate.position = Vector3(0.0, 0.51, 0.0)
			b_node.add_child(crate)

		barge_nodes.append(b_node)
	handles["barge_nodes"] = barge_nodes
