extends RefCounted

## Procedural 3D diorama builder for the Brotherhood Cliffside Sanctuary (`sanctuary`).
## Converts the 1800x1140 cliffside camp into a multi-level Octopath-style HD-2D
## miniature with broad surrounding highland meadows, sunken central gorge chasm,
## timber gorge bridge, 4 village buildings, canvas tents & stalls, 3 fenced
## livestock pastures, campfire hearth, spring well, winch posts, and egg pedestal.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const SanctuaryVillageDataScript := preload("res://scripts/regions/SanctuaryVillageData.gd")
const SanctuaryAct4Script := preload("res://scripts/regions/SanctuaryAct4.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(900.0, 570.0)
const WATER_Y := -0.82

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_CLAY_ROOF := "res://assets/hd2d/textures/tex_clay_roof.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_SAIL := "res://assets/hd2d/textures/tex_sail_canvas.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"

const GORGE_RECT := Rect2(720, -1200, 100, 3540)
const BRIDGE_RECT := Rect2(704, 696, 136, 92)


static func ground_y_at(p2d: Vector2) -> float:
	if BRIDGE_RECT.has_point(p2d):
		return 0.08
	if GORGE_RECT.has_point(p2d):
		return WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, _region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = bool(root.get_meta("open_world_chunk", false))
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.24, 0.38, 0.58),
			Color(0.60, 0.68, 0.74),
			Color(0.46, 0.52, 0.58),
			1.06,
			Color(1.0, 0.94, 0.84),
			0.0026
		)

	_build_ground_and_gorge(root, is_ow)
	_build_village_buildings(root)
	_build_tents_stalls_and_pastures(root, assets_ref, handles)
	_build_landmarks_and_lights(root, assets_ref, handles)
	return handles


static func _add_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = maxf(0.05, rect.size.x / PX_PER_M)
	var d: float = maxf(0.05, rect.size.y / PX_PER_M)
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material() -> ShaderMaterial:
	var splat_rect := Rect2(-200.0, -200.0, 2200.0, 1540.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 192)

	# Ch 1 (G): Organic meadow mottle + outer surrounding meadows + perimeter pine bases
	sc.paint_mottle(1, 0.68, 0.0052, 0.46, 211)
	for outer_r: Rect2 in [
		Rect2(-200, -200, 2200, 240),
		Rect2(-200, 1100, 2200, 240),
		Rect2(-200, 0, 240, 1140),
		Rect2(1760, 0, 240, 1140),
	]:
		sc.paint_rect(outer_r, 1, 0.85, 96.0, 28.0)
	for tp: Vector2 in [
		Vector2(56, 110), Vector2(640, 124), Vector2(880, 110), Vector2(1380, 110),
		Vector2(1742, 190), Vector2(1746, 480), Vector2(1744, 770), Vector2(1736, 1060),
		Vector2(64, 760), Vector2(62, 1065), Vector2(640, 1075), Vector2(870, 1065),
	]:
		sc.paint_circle(tp, 58.0, 1, 0.90, 56.0)

	# Ch 0 (R): Main camp trails + extra village paths + hearth/well/perch shoulder wear
	var dirt_trails: Array[Rect2] = [
		Rect2(175, 230, 345, 95),
		Rect2(205, 575, 165, 195),
		Rect2(308, 580, 64, 194),
		Rect2(372, 710, 332, 64),
		Rect2(836, 710, 376, 64),
		Rect2(960, 440, 190, 90),
		Rect2(1148, 450, 64, 260),
		Rect2(1108, 330, 144, 120),
	]
	dirt_trails.append_array(SanctuaryVillageDataScript.get_extra_dirt_trails())
	for dt: Rect2 in dirt_trails:
		sc.paint_rect(dt, 0, 1.0, 62.0, 36.0)
	sc.paint_circle(Vector2(416, 608), 58.0, 0, 0.96, 60.0) # Campfire hearth
	sc.paint_circle(Vector2(515, 222), 50.0, 0, 0.88, 54.0) # Spring well

	# Ch 2 (B): Anna & Virelai's cobblestone perch clearing framed with worn earthy shoulder
	var perch_r := Rect2(120, 320, 440, 260)
	sc.paint_rect(perch_r.grow(36.0), 0, 0.72, 64.0, 56.0)
	var perch_core := perch_r.grow(-16.0)
	sc.erase_rect(perch_core, 0, 44.0, 42.0)
	sc.erase_rect(perch_core, 1, 44.0, 42.0)
	sc.paint_rect(perch_r, 2, 1.0, 56.0, 48.0)

	# Ch 3 (A): Hog yard muddy floor + gorge bank rims + spring well damp edge
	sc.paint_rect(Rect2(932, 972, 220, 96), 3, 0.95, 52.0, 28.0)
	sc.paint_rect(Rect2(696, -200, 28, 1540), 3, 0.85, 48.0, 12.0)
	sc.paint_rect(Rect2(816, -200, 28, 1540), 3, 0.85, 48.0, 12.0)
	sc.paint_circle(Vector2(515, 222), 28.0, 3, 0.72, 40.0)

	return TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_FLEMISH_COBBLE,
		"tex_a": TEX_PEAT,
		"tint_base": Color(0.92, 0.97, 0.86),
		"tint_r": Color(0.96, 0.92, 0.86),
		"tint_g": Color(0.90, 0.95, 0.85),
		"tint_b": Color(0.94, 0.94, 0.92),
		"tint_a": Color(0.76, 0.66, 0.50),
		"uv_base": 0.48,
		"uv_r": 0.56,
		"uv_g": 0.44,
		"uv_b": 0.58,
		"uv_a": 0.60,
		"side_layer": 4,
		"wet_layer": 4,
		"wobble_world_m": 1.45,
		"edge_noise_amp": 0.38,
		"blend_sharpness": 0.54,
		"fusion_softness": 0.66,
		"seam_tint_amp": 0.16,
		"dist_anti_moire": 0.74,
		"macro_var_amp": 0.16,
	})


static func _build_ground_and_gorge(root: Node3D, is_ow: bool = false) -> void:
	# Deep gorge chasm seabed (clamped strictly to [0..1800, 0..1140] in open-world)
	var seabed_rect := Rect2(0, 0, 1800, 1140) if is_ow else Rect2(-1600, -1600, 5000, 4340)
	_add_slab(root, seabed_rect, -1.65, 0.40, TEX_PEAT, 0.45, Color(0.30, 0.36, 0.42))
	var splat_mat := _build_splat_material()

	# Broad surrounding highland/coastal cliff meadows (standalone only)
	if not is_ow:
		var outer_meadows: Array[Rect2] = [
			Rect2(-1600, -1600, 2320, 1600),
			Rect2(820, -1600, 2580, 1600),
			Rect2(-1600, 1140, 2320, 1600),
			Rect2(820, 1140, 2580, 1600),
			Rect2(-1600, 0, 1600, 1140),
			Rect2(1800, 0, 1600, 1140),
		]
		for om: Rect2 in outer_meadows:
			_add_slab(root, om, 0.0, 1.68, TEX_PINE_NEEDLES, 0.44, Color(0.92, 0.96, 0.88)).material_override = splat_mat

	# Main Sanctuary camp plateaus split around the central gorge chasm
	_add_slab(root, Rect2(0, 0, 720, 1140), 0.0, 1.68, TEX_MOSS, 0.48, Color(0.92, 0.97, 0.86)).material_override = splat_mat
	_add_slab(root, Rect2(820, 0, 980, 1140), 0.0, 1.68, TEX_MOSS, 0.48, Color(0.92, 0.97, 0.86)).material_override = splat_mat

	# Stone cliff rims lining the gorge chasm
	var g_y0: float = 0.0 if is_ow else -1200.0
	var g_h: float = 1140.0 if is_ow else 3540.0
	_add_slab(root, Rect2(712, g_y0, 8, g_h), 0.014, 1.70, TEX_STONE, 0.65, Color(0.84, 0.86, 0.90))
	_add_slab(root, Rect2(820, g_y0, 8, g_h), 0.014, 1.70, TEX_STONE, 0.65, Color(0.84, 0.86, 0.90))

	# Animated water plane inside the sunken central gorge chasm
	var gorge_r := Rect2(720, g_y0, 100, g_h)
	var water := HD2DLib.make_water_plane(
		Vector2(gorge_r.size.x / PX_PER_M, gorge_r.size.y / PX_PER_M),
		Color(0.04, 0.14, 0.22),
		Color(0.11, 0.28, 0.38),
		Color(0.36, 0.62, 0.72)
	)
	water.position = to_3d(gorge_r.get_center(), WATER_Y)
	root.add_child(water)

	# Timber gorge bridge (y = 0.08) + side rails + pilings
	_add_slab(root, BRIDGE_RECT, 0.08, 0.26, TEX_OAK, 0.72, Color(0.96, 0.92, 0.86))
	_add_slab(root, Rect2(BRIDGE_RECT.position.x, BRIDGE_RECT.position.y, BRIDGE_RECT.size.x, 7.0), 0.32, 0.24, TEX_TIMBER, 0.80)
	_add_slab(root, Rect2(BRIDGE_RECT.position.x, BRIDGE_RECT.end.y - 7.0, BRIDGE_RECT.size.x, 7.0), 0.32, 0.24, TEX_TIMBER, 0.80)
	for px: float in [738.0, 802.0]:
		for py: float in [704.0, 780.0]:
			var pile := HD2DLib.make_textured_cylinder(0.16, 0.18, 1.35, TEX_TIMBER, 0.85, 0.90)
			pile.position = to_3d(Vector2(px, py), -0.35)
			root.add_child(pile)

	# 3D treeline horizon perimeter ridges at ±52..58m (no 2D horizon sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 58.0, 52.0, Color(0.10, 0.17, 0.15))


static func _add_glowing_window(parent: Node3D, wall_pos: Vector3, win_sz: Vector2, emit_col: Color, energy: float = 1.65) -> void:
	var frame := HD2DLib.make_color_box(Vector3(win_sz.x + 0.12, win_sz.y + 0.12, 0.05), Color(0.18, 0.12, 0.08), 0.86)
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.025)
	parent.add_child(frame)

	var glass := HD2DLib.make_color_box(Vector3(win_sz.x, win_sz.y, 0.04), emit_col.darkened(0.20), 0.28, emit_col, energy, 0.05)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.065)
	parent.add_child(glass)


static func _build_pitched_building(
	parent: Node3D,
	rect: Rect2,
	wall_h: float,
	roof_h: float,
	wall_tex: String,
	roof_tex: String,
	_has_chimney: bool = false,
	window_emissive: Color = Color(0.96, 0.72, 0.34),
	tex_name: String = ""
) -> Node3D:
	var foot := Rect2(
		rect.position.x + 12.0,
		rect.position.y + rect.size.y * 0.34,
		maxf(48.0, rect.size.x - 24.0),
		maxf(44.0, rect.size.y * 0.62)
	)
	return BuildingComposer.build(
		parent,
		to_3d(foot.get_center(), 0.0),
		foot.size.x / PX_PER_M,
		wall_h,
		roof_h,
		foot.size.y / PX_PER_M,
		tex_name,
		wall_tex,
		roof_tex,
		true,
		window_emissive
	)


static func _build_village_buildings(root: Node3D) -> void:
	for b: Dictionary in SanctuaryVillageDataScript.get_building_placements():
		var tname: String = String(b["tex"])
		var r: Rect2 = b["rect"]
		match tname:
			"bldg_covert_lodge.png":
				var lodge := _build_pitched_building(root, r, 2.25, 1.25, TEX_TIMBER, TEX_SLATE_ROOF, true, Color(0.96, 0.74, 0.34), tname)
				HD2DLib.add_landmark_turrets_and_buttresses(lodge, Vector3(maxf(48.0, r.size.x - 24.0) / PX_PER_M, 2.25, maxf(44.0, r.size.y * 0.62) / PX_PER_M), TEX_STONE, TEX_SLATE_ROOF, 2, false)
			"bldg_covert_cottage.png":
				_build_pitched_building(root, r, 2.05, 1.15, TEX_PLASTER, TEX_CLAY_ROOF, true, Color(0.96, 0.74, 0.34), tname)
			"bldg_feed_barn.png":
				_build_pitched_building(root, r, 2.35, 1.35, TEX_BRICK, TEX_CLAY_ROOF, false, Color(0.96, 0.68, 0.30), tname)
			"prop_dragon_pavilion.png":
				var foot := Rect2(
					r.position.x + 12.0,
					r.position.y + r.size.y * 0.34,
					maxf(48.0, r.size.x - 24.0),
					maxf(44.0, r.size.y * 0.62)
				)
				var pav := Node3D.new()
				pav.position = to_3d(foot.get_center(), 0.0)
				root.add_child(pav)
				var pw: float = foot.size.x / PX_PER_M
				var pd: float = foot.size.y / PX_PER_M
				var floor_pad := HD2DLib.make_textured_box(Vector3(pw, 0.12, pd), TEX_STONE, 0.72, 0.90)
				floor_pad.position = Vector3(0.0, 0.06, 0.0)
				pav.add_child(floor_pad)
				for sx: float in [-pw * 0.44, pw * 0.44]:
					for sz: float in [-pd * 0.42, pd * 0.42]:
						var post := HD2DLib.make_textured_box(Vector3(0.22, 2.15, 0.22), TEX_TIMBER, 0.85, 0.88)
						post.position = Vector3(sx, 1.08, sz)
						pav.add_child(post)
				for ti in range(3):
					var frac := float(ti) / 3.0
					var span_z := (pd + 0.36) * (1.0 - frac * 0.72)
					var canopy := HD2DLib.make_textured_box(Vector3(pw + 0.36, 0.32, maxf(0.45, span_z)), TEX_SLATE_ROOF, 0.68, 0.84)
					canopy.position = Vector3(0.0, 2.25 + float(ti) * 0.28, 0.0)
					pav.add_child(canopy)


static func _build_tents_stalls_and_pastures(root: Node3D, assets_ref, handles: Dictionary) -> void:
	for item: Dictionary in SanctuaryVillageDataScript.get_tent_and_stall_placements():
		var tname: String = String(item["tex"])
		var ir: Rect2 = item["rect"]
		if tname.begins_with("prop_tent_"):
			var is_green := tname == "prop_tent_green.png"
			var tent_col := Color(0.28, 0.50, 0.34) if is_green else Color(0.80, 0.70, 0.50)
			var foot := Rect2(ir.position.x + 10.0, ir.position.y + ir.size.y * 0.30, maxf(36.0, ir.size.x - 20.0), maxf(32.0, ir.size.y * 0.65))
			var tw: float = foot.size.x / PX_PER_M
			var td: float = foot.size.y / PX_PER_M
			var tent := Node3D.new()
			tent.position = to_3d(foot.get_center(), 0.0)
			root.add_child(tent)
			# Crisp A-frame pitched canvas slopes + dark doorway + rolled flaps + guy stakes
			var slope_len := sqrt((td * 0.52) * (td * 0.52) + 1.18 * 1.18)
			var pitch_deg := rad_to_deg(atan2(1.18, td * 0.52))
			for side in [-1.0, 1.0]:
				var slope := HD2DLib.make_textured_box(Vector3(tw, 0.10, slope_len), TEX_SAIL, 0.72, 0.88, tent_col if side < 0.0 else tent_col.darkened(0.08))
				slope.position = Vector3(0.0, 0.68, side * td * 0.27)
				slope.rotation_degrees.x = side * pitch_deg
				tent.add_child(slope)
				for st_x: float in [-tw * 0.44, tw * 0.44]:
					var stake := HD2DLib.make_textured_box(Vector3(0.08, 0.24, 0.08), TEX_TIMBER, 0.85)
					stake.position = Vector3(st_x, 0.12, side * (td * 0.58))
					stake.rotation_degrees.x = side * 22.0
					tent.add_child(stake)
			var ridge := HD2DLib.make_textured_box(Vector3(tw + 0.18, 0.12, 0.12), TEX_TIMBER, 0.85, 0.88)
			ridge.position = Vector3(0.0, 1.24, 0.0)
			tent.add_child(ridge)
			var entry_dark := HD2DLib.make_color_box(Vector3(0.46, 0.84, td * 0.64), Color(0.09, 0.08, 0.10), 0.95)
			entry_dark.position = Vector3(0.0, 0.42, 0.02)
			tent.add_child(entry_dark)
			for fx: float in [-0.28, 0.28]:
				var flap := HD2DLib.make_textured_box(Vector3(0.14, 0.76, 0.12), TEX_SAIL, 0.80, 0.88, tent_col.lightened(0.12))
				flap.position = Vector3(fx, 0.38, td * 0.48)
				tent.add_child(flap)
		elif tname.begins_with("prop_stall_"):
			var is_food := tname == "prop_stall_food.png"
			var sw: float = maxf(40.0, ir.size.x - 16.0) / PX_PER_M
			var sd: float = maxf(28.0, ir.size.y * 0.62) / PX_PER_M
			var st := Node3D.new()
			st.position = to_3d(ir.get_center(), 0.0)
			root.add_child(st)
			var counter := HD2DLib.make_textured_box(Vector3(sw, 0.68, sd * 0.72), TEX_OAK, 0.80, 0.86)
			counter.position = Vector3(0.0, 0.34, sd * 0.12)
			st.add_child(counter)
			for sx: float in [-sw * 0.44, sw * 0.44]:
				for sz: float in [-sd * 0.40, sd * 0.40]:
					var post := HD2DLib.make_textured_box(Vector3(0.14, 1.65, 0.14), TEX_TIMBER, 0.85, 0.88)
					post.position = Vector3(sx, 0.82, sz)
					st.add_child(post)
			# Striped Flemish canvas awning
			var stripe_main := Color(0.76, 0.24, 0.20) if is_food else Color(0.22, 0.50, 0.34)
			var stripe_alt := Color(0.94, 0.90, 0.78)
			var n_stripes := 5
			var strip_w := (sw + 0.22) / float(n_stripes)
			for si in range(n_stripes):
				var awn := HD2DLib.make_textured_box(Vector3(strip_w, 0.14, sd + 0.22), TEX_SAIL, 0.78, 0.86, stripe_main if si % 2 == 0 else stripe_alt)
				awn.position = Vector3(-(sw + 0.22) * 0.5 + strip_w * (float(si) + 0.5), 1.72, 0.0)
				awn.rotation_degrees.x = 10.0
				st.add_child(awn)
			# Counter goods
			if is_food:
				for cx: float in [-0.36, -0.14]:
					var cheese := HD2DLib.make_color_box(Vector3(0.20, 0.14, 0.20), Color(0.92, 0.74, 0.26), 0.75)
					cheese.position = Vector3(cx, 0.75, 0.08)
					st.add_child(cheese)
				var loaf := HD2DLib.make_color_box(Vector3(0.24, 0.13, 0.18), Color(0.78, 0.52, 0.24), 0.82)
				loaf.position = Vector3(0.14, 0.74, 0.10)
				st.add_child(loaf)
				var jug := HD2DLib.make_textured_cylinder(0.08, 0.11, 0.24, TEX_STONE, 0.9)
				jug.position = Vector3(0.42, 0.80, 0.04)
				st.add_child(jug)
			else:
				var rope_c := HD2DLib.make_textured_cylinder(0.16, 0.16, 0.12, TEX_SAIL, 0.9, 0.9, Color(0.84, 0.72, 0.46))
				rope_c.position = Vector3(-0.34, 0.74, 0.08)
				st.add_child(rope_c)
				var bale := HD2DLib.make_textured_box(Vector3(0.32, 0.22, 0.24), TEX_TIMBER, 0.85, 0.85)
				bale.position = Vector3(0.04, 0.79, 0.06)
				st.add_child(bale)
				var lan := HD2DLib.make_color_box(Vector3(0.14, 0.20, 0.14), Color(0.98, 0.80, 0.32), 0.25, Color(1.0, 0.78, 0.30), 1.35)
				lan.position = Vector3(0.40, 0.78, 0.08)
				lan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				st.add_child(lan)
		elif tname == "prop_mess_table.png":
			var mw: float = ir.size.x / PX_PER_M
			var md: float = ir.size.y / PX_PER_M
			var tbl := HD2DLib.make_textured_box(Vector3(mw, 0.12, md * 0.65), TEX_OAK, 0.85, 0.86)
			tbl.position = to_3d(ir.get_center(), 0.56)
			root.add_child(tbl)
			for lx: float in [-mw * 0.38, mw * 0.38]:
				var leg := HD2DLib.make_textured_box(Vector3(0.14, 0.52, md * 0.55), TEX_TIMBER, 0.85, 0.88)
				leg.position = to_3d(ir.get_center(), 0.26) + Vector3(lx, 0.0, 0.0)
				root.add_child(leg)
		elif tname == "prop_stew_pot.png":
			var sp_pos := ir.get_center()
			var pot := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, 0.048, true, 0.20, true, true, 0.38, 0.24)
			pot.position = to_3d(sp_pos, 0.0)
			root.add_child(pot)
			var stew_halo := HD2DLib.make_soft_glow_halo(to_3d(sp_pos, 0.32), 0.50, Color(1.0, 0.62, 0.26), 0.26)
			root.add_child(stew_halo)
			handles["stew_halo"] = stew_halo
		else:
			var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, 0.048, true, 0.0, true, true, 0.36, 0.22)
			pspr.position = to_3d(ir.get_center(), 0.0)
			root.add_child(pspr)

	# 3 fenced livestock pastures as 3D timber posts + rails
	for seg: Dictionary in SanctuaryVillageDataScript.get_fence_segments():
		var p1: Vector2 = Vector2(seg["p1"])
		var p2: Vector2 = Vector2(seg["p2"])
		var mid: Vector2 = (p1 + p2) * 0.5
		var span: float = maxf(0.2, p1.distance_to(p2) / PX_PER_M)
		var is_h: bool = String(seg["kind"]) == "h"
		var rail_sz := Vector3(span, 0.09, 0.09) if is_h else Vector3(0.09, 0.09, span)
		for ry: float in [0.28, 0.58]:
			var rail := HD2DLib.make_textured_box(rail_sz, TEX_TIMBER, 0.85, 0.88)
			rail.position = to_3d(mid, ry)
			root.add_child(rail)
		var post_count := maxi(2, int(ceil(span / 1.4)) + 1)
		for pi in range(post_count):
			var pt2 := p1.lerp(p2, float(pi) / float(post_count - 1))
			var post := HD2DLib.make_textured_box(Vector3(0.14, 0.74, 0.14), TEX_TIMBER, 0.85, 0.88)
			post.position = to_3d(pt2, 0.37)
			root.add_child(post)

	# Hay bales
	for hp: Vector2 in SanctuaryVillageDataScript.get_hay_positions():
		var hspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_hay_bale.png"), "prop_hay_bale.png", 0.048, true, 0.0, true, true, 0.38, 0.24)
		hspr.position = to_3d(hp, 0.0)
		root.add_child(hspr)


static func _build_landmarks_and_lights(root: Node3D, assets_ref, handles: Dictionary) -> void:
	# Pine trees around perimeter
	for tp: Vector2 in [
		Vector2(56, 110), Vector2(640, 124), Vector2(880, 110), Vector2(1380, 110),
		Vector2(1742, 190), Vector2(1746, 480), Vector2(1744, 770), Vector2(1736, 1060),
		Vector2(64, 760), Vector2(62, 1065), Vector2(640, 1075), Vector2(870, 1065),
	]:
		var tspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_pine_tree.png"), "prop_pine_tree.png", 0.064, true, 0.0, true, true, 0.65, 0.42)
		tspr.position = to_3d(tp, 0.0)
		root.add_child(tspr)

	# Brotherhood banners
	for bp: Vector2 in [
		Vector2(140, 315), Vector2(540, 315), Vector2(690, 690), Vector2(850, 690),
		Vector2(1070, 320), Vector2(290, 290),
	]:
		var bspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_brotherhood_banner.png"), "prop_brotherhood_banner.png", 0.050, true, 0.0, true, true, 0.34, 0.22)
		bspr.position = to_3d(bp, 0.0)
		root.add_child(bspr)

	# Gorge winch posts
	for gp: Vector2 in [Vector2(680, 380), Vector2(860, 380)]:
		var wspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_winch_post.png"), "prop_winch_post.png", 0.050, true, 0.0, true, true, 0.34, 0.22)
		wspr.position = to_3d(gp, 0.0)
		root.add_child(wspr)

	# Campfire hearth + soft glow halo + ember particles
	var camp_pos := Vector2(416, 608)
	var camp_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_campfire_0.png"), "prop_campfire_0.png", 0.048, true, 0.35, true, true, 0.40, 0.26)
	camp_pos = Vector2(416, 608)
	camp_spr.position = to_3d(camp_pos, 0.0)
	root.add_child(camp_spr)
	handles["campfire_spr"] = camp_spr

	var camp_halo := HD2DLib.make_soft_glow_halo(to_3d(camp_pos, 0.36), 0.62, Color(1.0, 0.68, 0.28), 0.32)
	root.add_child(camp_halo)
	handles["campfire_halo"] = camp_halo

	var embers := HD2DLib.make_ember_particles(Vector3(0.24, 0.14, 0.24), 16)
	embers.position = to_3d(camp_pos, 0.24)
	root.add_child(embers)

	# Spring well
	var spring_pos := Vector2(515, 222)
	var spring_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_spring_well.png"), "prop_spring_well.png", 0.048, true, 0.0, true, true, 0.45, 0.28)
	spring_spr.position = to_3d(spring_pos, 0.0)
	root.add_child(spring_spr)

	# Drill board, harness rack, herb cauldron
	var drill_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_knot_drill_board.png"), "prop_knot_drill_board.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
	drill_spr.position = to_3d(Vector2(128, 622), 0.0)
	root.add_child(drill_spr)

	var rack_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_leather_rack.png"), "prop_leather_rack.png", 0.048, true, 0.0, true, true, 0.42, 0.26)
	rack_spr.position = to_3d(Vector2(220, 632), 0.0)
	root.add_child(rack_spr)

	var cauld_pos := Vector2(156, 228)
	var cauld_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_herb_cauldron.png"), "prop_herb_cauldron.png", 0.048, true, 0.15, true, true, 0.36, 0.22)
	cauld_spr.position = to_3d(cauld_pos, 0.0)
	root.add_child(cauld_spr)
	var cauld_halo := HD2DLib.make_soft_glow_halo(to_3d(cauld_pos, 0.38), 0.44, Color(0.55, 0.94, 0.66), 0.24)
	root.add_child(cauld_halo)

	# Signal pennant post (animated in stage)
	var mast_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_signal_mast_loose.png", "prop_brotherhood_banner.png"), "prop_signal_mast_loose.png", 0.052, true, 0.0, true, true, 0.34, 0.22)
	mast_spr.position = to_3d(Vector2(1110, 495), 0.0)
	root.add_child(mast_spr)
	handles["pennant_spr"] = mast_spr

	# Phase 4/5 Egg Pedestal + Intact Black-and-Gold Egg
	var ped_pos: Vector2 = SanctuaryAct4Script.PEDESTAL_POS
	var ped_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_egg_cradle_pedestal.png"), "prop_egg_cradle_pedestal.png", 0.048, true, 0.25, true, true, 0.36, 0.24)
	ped_spr.position = to_3d(ped_pos, 0.0)
	ped_spr.visible = false
	root.add_child(ped_spr)
	handles["pedestal_spr"] = ped_spr

	var egg_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_dragon_egg.png"), "prop_dragon_egg.png", 0.046, true, 0.45, true, false)
	egg_spr.position = to_3d(ped_pos, 0.42)
	egg_spr.visible = false
	root.add_child(egg_spr)
	handles["pedestal_egg_spr"] = egg_spr

	var ped_halo := HD2DLib.make_soft_glow_halo(to_3d(ped_pos, 0.56), 0.56, Color(0.98, 0.78, 0.28), 0.30)
	ped_halo.visible = false
	root.add_child(ped_halo)
	handles["pedestal_halo"] = ped_halo

	# Light candidates for 6-slot pooled lighting (no make_glow_bulb!)
	var lspecs: Array = [
		{"pos": to_3d(camp_pos, 0.55), "color": Color(1.0, 0.66, 0.30), "energy": 2.75, "range": 11.5, "attenuation": 1.45, "flicker_phase": 0.4, "flicker_amp": 0.10, "priority_bias": 1.4},
		{"pos": to_3d(Vector2(491, 814), 0.55), "color": Color(1.0, 0.64, 0.30), "energy": 2.40, "range": 10.0, "attenuation": 1.50, "flicker_phase": 1.7, "flicker_amp": 0.09},
		{"pos": to_3d(cauld_pos, 0.55), "color": Color(0.60, 0.94, 0.68), "energy": 1.85, "range": 8.5, "attenuation": 1.55, "flicker_phase": 2.3, "flicker_amp": 0.06},
		{"pos": to_3d(Vector2(770, 725), 1.05), "color": Color(1.0, 0.80, 0.42), "energy": 2.30, "range": 10.5, "attenuation": 1.50, "flicker_phase": 3.1, "flicker_amp": 0.07},
		{"pos": to_3d(Vector2(184, 150), 1.35), "color": Color(1.0, 0.78, 0.42), "energy": 2.10, "range": 9.5, "attenuation": 1.50, "flicker_phase": 4.2, "flicker_amp": 0.06},
		{"pos": to_3d(Vector2(416, 148), 1.35), "color": Color(1.0, 0.76, 0.40), "energy": 2.10, "range": 9.5, "attenuation": 1.50, "flicker_phase": 5.0, "flicker_amp": 0.06},
		{"pos": to_3d(Vector2(1309, 268), 1.25), "color": Color(0.95, 0.82, 0.50), "energy": 2.10, "range": 10.0, "attenuation": 1.50, "flicker_phase": 0.9, "flicker_amp": 0.06},
		{"pos": to_3d(Vector2(980, 882), 1.35), "color": Color(1.0, 0.76, 0.42), "energy": 2.00, "range": 9.5, "attenuation": 1.50, "flicker_phase": 2.8, "flicker_amp": 0.06},
	]
	handles["lantern_specs"] = lspecs
