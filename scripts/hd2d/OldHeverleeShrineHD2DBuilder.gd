extends RefCounted

## Procedural 3D diorama builder for First Golden Dragon Shrine (`old_heverlee_shrine`).
## Builds a monumental Octopath-style HD-2D cutaway subterranean Golden Dragon Temple
## partitioned into 3 strictly isolated chamber roots + shared threshold archways:
##   Room 0 (West): Recessed Devildragon Relief Apse, colonnade pillars, crimson-gold runner, boulder groove,
##                  fallen Inquisitor sapper alcove, Reset Lever, Bronze Plate, Serpent Vent, Portcullis 1.
##   Room 1 (Mid):  Subterranean waterfall chasm with mist & broken bridge stubs, rhythmic floor spike plates,
##                  Twin Braziers, glowing Runic Conduits, Spike Suppression Lever, Secret Reliquary Chest, Portcullis 2.
##   Room 2 (East): 4 Sanctum Flame Columns, Ancient Vow Tablet, stepped golden sunburst dais, Sanctum Key,
##                  Golden Bond Pulse ring, sliding East Wall Seal & sun-lit 3D Escape Stairs.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MapData := preload("res://scripts/regions/OldHeverleeShrineMapData.gd")

const PX_PER_M := 40.0
const ORIGIN_2D := Vector2(800.0, 480.0)
const WATER_Y := -0.82

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"
const TEX_ROCK := "res://assets/hd2d/textures/tex_cliff_rock_strata.png"
const TEX_STAIRS := "res://assets/hd2d/textures/tex_stone_stairs.png"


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
		var m: MeshInstance3D = _add_color_rect(parent, aprons[idx], -1.65, 0.65, col, 0.98)
		m.name = "InteriorDarkSkirt_%d" % idx
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var env_pack: Dictionary = HD2DLib.setup_diorama_environment(
		root,
		Color(0.02, 0.02, 0.03),
		Color(0.03, 0.03, 0.05),
		Color(0.02, 0.02, 0.03),
		0.48,
		Color(0.84, 0.86, 0.98),
		0.0055
	)
	_configure_dark_interior_env(env_pack, Color(0.16, 0.16, 0.22))
	handles["env_pack"] = env_pack

	var active_ch: int = 0
	if region_ref != null and "player" in region_ref and region_ref.player != null:
		var px: float = float(region_ref.player.position.x)
		if px >= 1087.0:
			active_ch = 2
		elif px >= 553.0:
			active_ch = 1

	var chamber_roots: Dictionary = {}
	for ci in range(3):
		var croot := Node3D.new()
		croot.name = "ChamberRoot_%d" % ci
		croot.visible = (ci == active_ch)
		root.add_child(croot)
		chamber_roots[ci] = croot
	handles["chamber_roots"] = chamber_roots

	var thresh_01 := Node3D.new()
	thresh_01.name = "ThresholdRoot_01"
	thresh_01.visible = (active_ch == 0 or active_ch == 1)
	root.add_child(thresh_01)
	handles["threshold_01"] = thresh_01

	var thresh_12 := Node3D.new()
	thresh_12.name = "ThresholdRoot_12"
	thresh_12.visible = (active_ch == 1 or active_ch == 2)
	root.add_child(thresh_12)
	handles["threshold_12"] = thresh_12

	handles["conduits"] = {"plate": [], "gate1": [], "sconce_w": [], "sconce_e": []}

	_build_chamber0(chamber_roots[0], region_ref, assets_ref, handles)
	_build_threshold_01(thresh_01, handles)
	_build_chamber1(chamber_roots[1], assets_ref, handles)
	_build_threshold_12(thresh_12, handles)
	_build_chamber2(chamber_roots[2], assets_ref, handles)
	return handles


static func _add_box_at_rect(parent: Node3D, rect: Rect2, y_bot: float, height: float, tex_path: String, uv_dens: float = 0.65, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, height, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _add_color_rect(parent: Node3D, rect: Rect2, y_bot: float, height: float, col: Color, rough: float = 0.86, emit_col: Color = Color.BLACK, emit_energy: float = 0.0, metal: float = 0.10) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_color_box(Vector3(w, height, d), col, rough, emit_col, emit_energy, metal)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_cutaway_wall(parent: Node3D, rect: Rect2, height: float, cutaway_dir: Vector2 = Vector2.ZERO) -> void:
	var wm := _add_box_at_rect(parent, rect, 0.0, height, TEX_BASALT, 0.65, Color(0.76, 0.76, 0.84))
	var cap := Rect2(rect.position - Vector2(2, 2), rect.size + Vector2(4, 4))
	var cm := _add_box_at_rect(parent, cap, height, 0.10, TEX_BASALT, 0.72, Color(0.88, 0.86, 0.92))
	if cutaway_dir.length_squared() > 0.01:
		HD2DLib.tag_cutaway_wall(wm, cutaway_dir)
		HD2DLib.tag_cutaway_wall(cm, cutaway_dir)


static func _add_pillars(parent: Node3D, pts: Array[Vector2]) -> void:
	for p: Vector2 in pts:
		var base := HD2DLib.make_textured_box(Vector3(0.68, 0.22, 0.68), TEX_BASALT, 0.75, 0.88, Color(0.72, 0.72, 0.80))
		base.position = to_3d(p, 0.11)
		parent.add_child(base)
		var shaft := HD2DLib.make_textured_cylinder(0.22, 0.25, 2.10, TEX_STONE, 0.70, 0.86, Color(0.66, 0.65, 0.74))
		shaft.position = to_3d(p, 1.25)
		parent.add_child(shaft)
		var cap := HD2DLib.make_color_box(Vector3(0.62, 0.16, 0.62), Color(0.80, 0.64, 0.28), 0.48, Color.BLACK, 0.0, 0.42)
		cap.position = to_3d(p, 2.36)
		parent.add_child(cap)


static func _add_wall_braziers(parent: Node3D, assets_ref, pts: Array[Vector2]) -> void:
	if assets_ref == null:
		return
	for wb: Vector2 in pts:
		var bspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_wall_brazier.png", "prop_shrine_sconce_on.png"), "prop_wall_brazier.png", 0.048, true, 0.45)
		bspr.position = to_3d(wb, 0.65)
		parent.add_child(bspr)
		var bhalo := HD2DLib.make_soft_glow_halo(to_3d(wb, 1.32), 0.52, Color(1.0, 0.74, 0.28), 0.28)
		parent.add_child(bhalo)


static func _add_guardians(parent: Node3D, pts: Array[Vector2]) -> void:
	for gs: Vector2 in pts:
		var plinth := HD2DLib.make_textured_box(Vector3(0.56, 0.28, 0.56), TEX_BASALT, 0.75, 0.86, Color(0.62, 0.62, 0.70))
		plinth.position = to_3d(gs, 0.14)
		parent.add_child(plinth)
		var obelisk := HD2DLib.make_textured_box(Vector3(0.32, 1.12, 0.32), TEX_BASALT, 0.72, 0.80, Color(0.46, 0.46, 0.56))
		obelisk.position = to_3d(gs, 0.84)
		parent.add_child(obelisk)
		var band := HD2DLib.make_color_box(Vector3(0.38, 0.10, 0.38), Color(0.86, 0.68, 0.26), 0.40, Color(0.88, 0.70, 0.26), 0.22, 0.52)
		band.position = to_3d(gs, 1.18)
		parent.add_child(band)
		var finial := HD2DLib.make_color_box(Vector3(0.18, 0.22, 0.18), Color(0.92, 0.74, 0.30), 0.38, Color(0.94, 0.76, 0.32), 0.30, 0.55)
		finial.position = to_3d(gs, 1.50)
		finial.rotation_degrees.y = 45.0
		parent.add_child(finial)


static func _add_rubble(parent: Node3D, pts: Array[Vector2]) -> void:
	for ri in range(pts.size()):
		var rb := pts[ri]
		var block := HD2DLib.make_textured_box(Vector3(0.42, 0.22, 0.30), TEX_STONE, 0.78, 0.90, Color(0.48, 0.48, 0.54))
		block.position = to_3d(rb, 0.11)
		block.rotation_degrees = Vector3(6.0, float(ri * 37), -4.0)
		parent.add_child(block)


static func _add_conduits_for_groups(parent: Node3D, groups: Array[String], handles: Dictionary) -> void:
	var conduits: Dictionary = handles.get("conduits", {})
	for seg: Dictionary in MapData.get_conduit_segments():
		var grp := String(seg["group"])
		if not groups.has(grp):
			continue
		var r := Rect2(seg["rect"])
		var cm := _add_color_rect(parent, r, 0.004, 0.010, Color(0.30, 0.24, 0.16), 0.48, Color(0.95, 0.78, 0.28), 0.0, 0.45)
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if conduits.has(grp):
			(conduits[grp] as Array).append(cm)


static func _build_sculpted_portcullis(parent: Node3D, gate_rect: Rect2) -> Node3D:
	var gnode := Node3D.new()
	gnode.position = to_3d(gate_rect.get_center(), 0.0)
	parent.add_child(gnode)
	var depth_m: float = gate_rect.size.y / PX_PER_M
	for bi in range(5):
		var z_off: float = lerpf(-depth_m * 0.40, depth_m * 0.40, float(bi) / 4.0)
		var bar := HD2DLib.make_color_box(Vector3(0.10, 2.24, 0.09), Color(0.18, 0.19, 0.24), 0.42, Color.BLACK, 0.0, 0.62)
		bar.position = Vector3(0.0, 1.12, z_off)
		gnode.add_child(bar)
	for cy: float in [0.45, 1.15, 1.85]:
		var beam := HD2DLib.make_color_box(Vector3(0.15, 0.11, depth_m * 0.92), Color(0.24, 0.24, 0.30), 0.44, Color.BLACK, 0.0, 0.58)
		beam.position = Vector3(0.0, cy, 0.0)
		gnode.add_child(beam)
	var crest := HD2DLib.make_color_box(Vector3(0.19, 0.24, 0.26), Color(0.88, 0.70, 0.26), 0.38, Color(0.90, 0.72, 0.28), 0.22, 0.55)
	crest.position = Vector3(0.0, 1.15, 0.0)
	gnode.add_child(crest)
	return gnode


static func _build_chamber0(parent: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	var plinth_r := Rect2(52, 92, 520, 776)
	var plinth := _add_color_rect(parent, plinth_r, -1.65, 0.65, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(parent, plinth_r, 2200.0)

	_add_box_at_rect(parent, Rect2(112, 152, 422, 656), -1.05, 1.05, TEX_STONE, 0.62, Color(0.48, 0.47, 0.54))

	# Crimson & gold processional sanctuary runner (split around boulder track)
	for seg_y: Array in [[224.0, 226.0], [510.0, 248.0]]:
		var runner := _add_color_rect(parent, Rect2(292, float(seg_y[0]), 72, float(seg_y[1])), 0.0, 0.008, Color(0.38, 0.12, 0.15), 0.92)
		runner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for rx: float in [292.0, 360.0]:
			var trim := _add_color_rect(parent, Rect2(rx, float(seg_y[0]), 4, float(seg_y[1])), 0.005, 0.005, Color(0.84, 0.68, 0.28), 0.60, Color(0.76, 0.58, 0.22), 0.10, 0.35)
			trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Carved basalt boulder slide track
	var track := _add_color_rect(parent, Rect2(212, 464, 200, 32), 0.0, 0.007, Color(0.18, 0.18, 0.22), 0.90)
	track.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ty: float in [464.0, 494.0]:
		var rail := _add_color_rect(parent, Rect2(212, ty, 200, 3), 0.004, 0.005, Color(0.70, 0.56, 0.26), 0.55, Color.BLACK, 0.0, 0.35)
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Raised apse apron beneath the Devildragon Relief
	var apse := _add_color_rect(parent, Rect2(248, 156, 160, 68), 0.0, 0.012, Color(0.24, 0.22, 0.28), 0.84)
	apse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_color_rect(parent, Rect2(248, 222, 160, 4), 0.006, 0.008, Color(0.86, 0.70, 0.30), 0.50, Color(0.84, 0.66, 0.24), 0.12, 0.40)

	# Outer cutaway walls for Room 0
	_build_cutaway_wall(parent, Rect2(60, 100, 474, 52), 2.55, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(60, 152, 52, 656), 2.55, Vector2(-1, 0))
	var frieze := _add_color_rect(parent, Rect2(112, 150, 422, 6), 2.15, 0.10, Color(0.82, 0.66, 0.28), 0.45, Color(0.76, 0.58, 0.22), 0.12, 0.45)
	HD2DLib.tag_cutaway_wall(frieze, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(60, 808, 474, 52), 0.38)

	_add_conduits_for_groups(parent, ["plate", "gate1"], handles)
	_add_pillars(parent, [Vector2(204, 244), Vector2(452, 244), Vector2(204, 646), Vector2(452, 646)])
	_add_guardians(parent, [Vector2(506, 404), Vector2(506, 556)])
	_add_rubble(parent, [Vector2(146, 212), Vector2(154, 704), Vector2(496, 744)])

	# Sculpted 3D Gothic Arch Niche framing the Devildragon Bas-Relief
	var relief_arch := HD2DLib.make_textured_box(Vector3(2.30, 2.05, 0.22), TEX_BASALT, 0.70, 0.84, Color(0.54, 0.52, 0.62))
	relief_arch.position = to_3d(MapData.RELIEF_POS + Vector2(0, -18), 1.02)
	parent.add_child(relief_arch)
	var relief_lintel := HD2DLib.make_color_box(Vector3(2.44, 0.14, 0.28), Color(0.86, 0.68, 0.26), 0.42, Color(0.86, 0.68, 0.26), 0.18, 0.48)
	relief_lintel.position = to_3d(MapData.RELIEF_POS + Vector2(0, -18), 2.08)
	parent.add_child(relief_lintel)

	# Serpent Vent wall flue frame
	var vent_frame := HD2DLib.make_textured_box(Vector3(0.32, 0.96, 1.04), TEX_BASALT, 0.72, 0.84, Color(0.56, 0.54, 0.64))
	vent_frame.position = to_3d(Vector2(526, MapData.SERPENT_VENT_POS.y), 0.48)
	parent.add_child(vent_frame)

	if assets_ref != null:
		var south_stairs := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crypt_stairs.png"), "prop_crypt_stairs.png", 0.052)
		south_stairs.position = to_3d(MapData.EXIT_SOUTH_RECT.get_center(), 0.02)
		parent.add_child(south_stairs)

		_add_wall_braziers(parent, assets_ref, [Vector2(228, 162), Vector2(428, 162)])

		var note_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_dropped_note.png"), "prop_dropped_note.png", 0.046, false, 0.28)
		note_spr.position = to_3d(MapData.SCOUT_NOTE_POS, 0.025)
		parent.add_child(note_spr)

		var relief_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_devildragon_relief.png"), "prop_devildragon_relief.png", 0.062, true, 0.12)
		relief_spr.position = to_3d(MapData.RELIEF_POS, 0.52)
		parent.add_child(relief_spr)

		var plate_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_weight_plate_up.png"), "prop_weight_plate_up.png", 0.048, false, 0.0, false)
		plate_spr.offset = Vector2.ZERO
		plate_spr.position = to_3d(MapData.PLATE_POS, 0.022)
		parent.add_child(plate_spr)
		handles["plate_spr"] = plate_spr

		var vent_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_serpent_vent.png"), "prop_shrine_serpent_vent.png", 0.046, false)
		vent_spr.rotation_degrees.y = -90.0
		vent_spr.position = to_3d(Vector2(516, MapData.SERPENT_VENT_POS.y), 0.48)
		parent.add_child(vent_spr)
		handles["vent_spr"] = vent_spr

		var bpos: Vector2 = region_ref.boulder_pos if region_ref != null else MapData.BOULDER_START_POS
		var boulder_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_boulder.png"), "prop_shrine_boulder.png", 0.056, true, 0.0, true, true, 0.44, 0.28)
		boulder_spr.position = to_3d(bpos, 0.0)
		parent.add_child(boulder_spr)
		handles["boulder_spr"] = boulder_spr

		var reset_lev := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_medieval_lever_idle.png"), "prop_medieval_lever_idle.png", 0.048, true, 0.0, true, true, 0.26, 0.18)
		reset_lev.position = to_3d(MapData.RESET_LEVER_POS, 0.0)
		parent.add_child(reset_lev)
		handles["reset_lever_spr"] = reset_lev

	var motes := HD2DLib.make_ember_particles(Vector3(5.2, 1.4, 6.5), 16)
	motes.position = to_3d(Vector2(323.0, 480.0), 0.8)
	parent.add_child(motes)
	parent.add_child(HD2DLib.make_god_ray_beam(to_3d(MapData.RELIEF_POS + Vector2(8, 38), 1.6), 4.0, 1.05, Color(0.76, 0.84, 1.0, 0.10), Vector3(-28.0, -14.0, 0.0)))


static func _build_threshold_01(parent: Node3D, handles: Dictionary) -> void:
	_add_box_at_rect(parent, Rect2(534, 434, 38, 92), -1.05, 1.05, TEX_STONE, 0.62, Color(0.48, 0.47, 0.54))
	_build_cutaway_wall(parent, Rect2(534, 100, 38, 52), 2.55, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(534, 808, 38, 52), 0.38)
	_build_cutaway_wall(parent, Rect2(534, 152, 38, 282), 2.45)
	_build_cutaway_wall(parent, Rect2(534, 526, 38, 282), 2.45)
	_add_box_at_rect(parent, Rect2(530, 428, 46, 104), 2.25, 0.32, TEX_BASALT, 0.70, Color(0.84, 0.82, 0.90))
	_add_color_rect(parent, Rect2(528, 468, 50, 24), 2.22, 0.36, Color(0.86, 0.68, 0.26), 0.42, Color(0.88, 0.70, 0.26), 0.24, 0.52)
	var g1 := _build_sculpted_portcullis(parent, MapData.GATE1_RECT)
	handles["gate1_mesh"] = g1
	handles["gate1_closed_y"] = 0.0


static func _build_chamber1(parent: Node3D, assets_ref, handles: Dictionary) -> void:
	var plinth_r := Rect2(572, 92, 496, 776)
	var plinth := _add_color_rect(parent, plinth_r, -1.65, 0.65, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(parent, plinth_r, 2200.0)

	# Room 2 floors split around CHASM_RECT
	var fl := Rect2(572, 152, 496, 656)
	var r_l := Rect2(fl.position.x, fl.position.y, MapData.CHASM_RECT.position.x - fl.position.x, fl.size.y)
	var r_r := Rect2(MapData.CHASM_RECT.end.x, fl.position.y, fl.end.x - MapData.CHASM_RECT.end.x, fl.size.y)
	_add_box_at_rect(parent, r_l, -1.05, 1.05, TEX_STONE, 0.62, Color(0.46, 0.46, 0.53))
	_add_box_at_rect(parent, r_r, -1.05, 1.05, TEX_STONE, 0.62, Color(0.46, 0.46, 0.53))

	_add_ground_slab_chasm(parent)

	# Golden chasm bank rims + broken stone bridge stubs + sunken pier
	_add_color_rect(parent, Rect2(MapData.CHASM_RECT.position.x - 5, MapData.CHASM_RECT.position.y, 7, MapData.CHASM_RECT.size.y), 0.0, 0.032, Color(0.84, 0.68, 0.30), 0.52, Color.BLACK, 0.0, 0.38)
	_add_color_rect(parent, Rect2(MapData.CHASM_RECT.end.x - 2, MapData.CHASM_RECT.position.y, 7, MapData.CHASM_RECT.size.y), 0.0, 0.032, Color(0.84, 0.68, 0.30), 0.52, Color.BLACK, 0.0, 0.38)
	_add_box_at_rect(parent, Rect2(758, 456, 26, 48), -0.18, 0.19, TEX_STONE, 0.70, Color(0.54, 0.52, 0.58))
	_add_box_at_rect(parent, Rect2(860, 456, 26, 48), -0.18, 0.19, TEX_STONE, 0.70, Color(0.54, 0.52, 0.58))
	_add_box_at_rect(parent, Rect2(806, 462, 32, 36), -1.35, 0.58, TEX_ROCK, 0.65, Color(0.32, 0.36, 0.40))

	# Outer cutaway walls for Room 1
	_build_cutaway_wall(parent, Rect2(572, 100, 496, 52), 2.55, Vector2(0, -1))
	var frieze := _add_color_rect(parent, Rect2(572, 150, 496, 6), 2.15, 0.10, Color(0.82, 0.66, 0.28), 0.45, Color(0.76, 0.58, 0.22), 0.12, 0.45)
	HD2DLib.tag_cutaway_wall(frieze, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(572, 808, 496, 52), 0.38)

	_add_conduits_for_groups(parent, ["sconce_w", "sconce_e"], handles)
	_add_pillars(parent, [Vector2(624, 244), Vector2(624, 686), Vector2(1020, 720)])
	_add_guardians(parent, [Vector2(1042, 404), Vector2(1042, 556)])
	_add_rubble(parent, [Vector2(612, 764)])

	if assets_ref != null:
		_add_wall_braziers(parent, assets_ref, [Vector2(636, 162)])

		var spike_lev := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_medieval_lever_idle.png"), "prop_medieval_lever_idle.png", 0.048, true, 0.0, true, true, 0.26, 0.18)
		spike_lev.position = to_3d(MapData.SPIKE_LEVER_POS, 0.0)
		parent.add_child(spike_lev)
		handles["spike_lever_spr"] = spike_lev

		var spike_sprites: Array = []
		for tr: Dictionary in MapData.get_spike_traps():
			var tp := Vector2(tr["pos"])
			var sspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_floor_spikes_down.png"), "prop_floor_spikes_down.png", 0.048, false, 0.0, false)
			sspr.offset = Vector2.ZERO
			sspr.position = to_3d(tp, 0.024)
			parent.add_child(sspr)
			spike_sprites.append(sspr)
		handles["spike_sprites"] = spike_sprites

		var chest_tex := "prop_treasure_chest_open.png" if GameState.shrine_secret_chest_open else "prop_treasure_chest_closed.png"
		var chest_spr := HD2DLib.make_sprite3d(assets_ref.get_tex(chest_tex), chest_tex, 0.052, true, 0.14, true, true, 0.36, 0.24)
		chest_spr.position = to_3d(MapData.SECRET_CHEST_POS, 0.0)
		parent.add_child(chest_spr)
		var chest_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.SECRET_CHEST_POS, 0.55), 0.56, Color(1.0, 0.84, 0.34), 0.28)
		chest_halo.visible = not GameState.shrine_secret_chest_open
		parent.add_child(chest_halo)
		handles["secret_chest_spr"] = chest_spr
		handles["secret_chest_halo"] = chest_halo

		for cp: Vector2 in [MapData.CHASM_POST_W, MapData.CHASM_POST_E]:
			var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_winch_post.png", "prop_rigging_post.png"), "prop_winch_post.png", 0.052, true, 0.20, true, true, 0.30, 0.20)
			pspr.position = to_3d(cp, 0.0)
			parent.add_child(pspr)

		var sw_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_sconce_off.png"), "prop_shrine_sconce_off.png", 0.054, true, 0.0, true, true, 0.34, 0.22)
		sw_spr.position = to_3d(MapData.SCONCE_W_POS, 0.0)
		parent.add_child(sw_spr)
		var sw_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.SCONCE_W_POS, 0.96), 0.68, Color(1.0, 0.78, 0.30), 0.36)
		sw_halo.visible = false
		parent.add_child(sw_halo)
		handles["sconce_w_spr"] = sw_spr
		handles["sconce_w_halo"] = sw_halo

		var se_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_sconce_off.png"), "prop_shrine_sconce_off.png", 0.054, true, 0.0, true, true, 0.34, 0.22)
		se_spr.position = to_3d(MapData.SCONCE_E_POS, 0.0)
		parent.add_child(se_spr)
		var se_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.SCONCE_E_POS, 0.96), 0.68, Color(1.0, 0.78, 0.30), 0.36)
		se_halo.visible = false
		parent.add_child(se_halo)
		handles["sconce_e_spr"] = se_spr
		handles["sconce_e_halo"] = se_halo

	var motes := HD2DLib.make_ember_particles(Vector3(5.8, 1.4, 6.5), 14)
	motes.position = to_3d(Vector2(820.0, 480.0), 0.8)
	parent.add_child(motes)
	var mist := HD2DLib.make_mist_particles(Vector3(1.6, 0.8, 6.2), 28)
	mist.position = to_3d(MapData.CHASM_RECT.get_center(), -0.35)
	parent.add_child(mist)


static func _build_threshold_12(parent: Node3D, handles: Dictionary) -> void:
	_add_box_at_rect(parent, Rect2(1068, 434, 38, 92), -1.05, 1.05, TEX_STONE, 0.62, Color(0.48, 0.47, 0.54))
	_build_cutaway_wall(parent, Rect2(1068, 100, 38, 52), 2.55, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(1068, 808, 38, 52), 0.38)
	_build_cutaway_wall(parent, Rect2(1068, 152, 38, 282), 2.45)
	_build_cutaway_wall(parent, Rect2(1068, 526, 38, 282), 2.45)
	_add_box_at_rect(parent, Rect2(1064, 428, 46, 104), 2.25, 0.32, TEX_BASALT, 0.70, Color(0.84, 0.82, 0.90))
	_add_color_rect(parent, Rect2(1062, 468, 50, 24), 2.22, 0.36, Color(0.86, 0.68, 0.26), 0.42, Color(0.88, 0.70, 0.26), 0.24, 0.52)
	var g2 := _build_sculpted_portcullis(parent, MapData.GATE2_RECT)
	handles["gate2_mesh"] = g2
	handles["gate2_closed_y"] = 0.0


static func _build_chamber2(parent: Node3D, assets_ref, handles: Dictionary) -> void:
	var plinth_r := Rect2(1106, 92, 446, 776)
	var plinth := _add_color_rect(parent, plinth_r, -1.65, 0.65, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(parent, plinth_r, 2200.0)

	_add_box_at_rect(parent, Rect2(1106, 152, 386, 656), -1.05, 1.05, TEX_STONE, 0.62, Color(0.48, 0.47, 0.54))

	# Outer cutaway walls for Room 2 (East wall split around escape stairs y=444..516)
	_build_cutaway_wall(parent, Rect2(1106, 100, 438, 52), 2.55, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(1492, 152, 52, 292), 2.55, Vector2(1, 0))
	_build_cutaway_wall(parent, Rect2(1492, 516, 52, 292), 2.55, Vector2(1, 0))
	var frieze := _add_color_rect(parent, Rect2(1106, 150, 386, 6), 2.15, 0.10, Color(0.82, 0.66, 0.28), 0.45, Color(0.76, 0.58, 0.22), 0.12, 0.45)
	HD2DLib.tag_cutaway_wall(frieze, Vector2(0, -1))
	_build_cutaway_wall(parent, Rect2(1106, 808, 438, 52), 0.38)

	# Hidden East Wall Seal slab & 3D ascending stairs
	var seal_root := Node3D.new()
	seal_root.position = to_3d(Vector2(1418, 480), 0.0)
	parent.add_child(seal_root)
	var seal_slab := HD2DLib.make_textured_box(Vector3(0.42, 2.48, 1.96), TEX_BASALT, 0.65, 0.85, Color(0.70, 0.68, 0.78))
	seal_slab.position = Vector3(0.0, 1.24, 0.0)
	seal_root.add_child(seal_slab)
	var seal_band := HD2DLib.make_color_box(Vector3(0.46, 0.16, 1.84), Color(0.86, 0.68, 0.26), 0.42, Color(0.88, 0.70, 0.26), 0.22, 0.48)
	seal_band.position = Vector3(0.0, 1.24, 0.0)
	seal_root.add_child(seal_band)
	handles["east_seal_node"] = seal_root
	handles["east_seal_closed_z"] = seal_root.position.z

	var stairs_root := Node3D.new()
	stairs_root.position = to_3d(Vector2(1456, 480), 0.0)
	parent.add_child(stairs_root)
	for si in range(5):
		var step_h := 0.18 * float(si + 1)
		var step_m := HD2DLib.make_textured_box(Vector3(0.28, step_h, 1.56), TEX_STAIRS, 0.75, 0.86, Color(0.76, 0.74, 0.80))
		step_m.position = Vector3(-0.56 + float(si) * 0.28, step_h * 0.5, 0.0)
		stairs_root.add_child(step_m)
	handles["east_stairs_3d"] = stairs_root

	# Layered Obsidian & Gold Sunburst Sanctum Dais
	var dais_outer := HD2DLib.make_color_box(Vector3(4.6, 0.010, 4.6), Color(0.18, 0.17, 0.22), 0.78, Color.BLACK, 0.0, 0.25)
	dais_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dais_outer.position = to_3d(MapData.PEDESTAL_POS, 0.005)
	parent.add_child(dais_outer)
	var dais_gold := HD2DLib.make_color_box(Vector3(3.6, 0.014, 3.6), Color(0.78, 0.62, 0.24), 0.48, Color(0.86, 0.68, 0.26), 0.20, 0.45)
	dais_gold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dais_gold.position = to_3d(MapData.PEDESTAL_POS, 0.008)
	dais_gold.rotation_degrees.y = 45.0
	parent.add_child(dais_gold)
	var dais_inner := HD2DLib.make_color_box(Vector3(2.5, 0.016, 2.5), Color(0.14, 0.13, 0.18), 0.62, Color(0.90, 0.72, 0.28), 0.10, 0.35)
	dais_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dais_inner.position = to_3d(MapData.PEDESTAL_POS, 0.010)
	parent.add_child(dais_inner)

	# Golden Bond Pulse expanding ring
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 1.0
	ring_mesh.bottom_radius = 1.0
	ring_mesh.height = 0.03
	ring_mesh.radial_segments = 28
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.86, 0.34, 0.0)
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = ring_mesh
	ring_mi.material_override = ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mi.position = to_3d(MapData.PEDESTAL_POS, 0.04)
	ring_mi.visible = false
	parent.add_child(ring_mi)
	handles["pulse_ring"] = ring_mi

	# 4 Towering Sanctum Flame Columns
	var sanctum_flames: Array = []
	for sc: Vector2 in MapData.get_sanctum_columns():
		var sbase := HD2DLib.make_textured_box(Vector3(0.72, 0.26, 0.72), TEX_BASALT, 0.75, 0.86, Color(0.66, 0.64, 0.74))
		sbase.position = to_3d(sc, 0.13)
		parent.add_child(sbase)
		var sshaft := HD2DLib.make_textured_cylinder(0.22, 0.26, 1.95, TEX_BASALT, 0.68, 0.84, Color(0.56, 0.54, 0.64))
		sshaft.position = to_3d(sc, 1.22)
		parent.add_child(sshaft)
		var collar := HD2DLib.make_color_box(Vector3(0.58, 0.12, 0.58), Color(0.86, 0.68, 0.26), 0.42, Color(0.86, 0.68, 0.26), 0.18, 0.50)
		collar.position = to_3d(sc, 2.24)
		parent.add_child(collar)
		var bulb := HD2DLib.make_glow_bulb(to_3d(sc, 2.44), 0.16, Color(1.0, 0.84, 0.34), 3.0)
		bulb.visible = GameState.boy_heverlee_relic_found
		parent.add_child(bulb)
		var halo := HD2DLib.make_soft_glow_halo(to_3d(sc, 2.48), 0.78, Color(1.0, 0.82, 0.32), 0.38)
		halo.visible = GameState.boy_heverlee_relic_found
		parent.add_child(halo)
		sanctum_flames.append({"bulb": bulb, "halo": halo})
	handles["sanctum_flames"] = sanctum_flames

	# Ancient Golden Vow Tablet stele
	var stele := HD2DLib.make_textured_box(Vector3(1.10, 1.48, 0.18), TEX_BASALT, 0.75, 0.82, Color(0.52, 0.50, 0.60))
	stele.position = to_3d(MapData.TABLET_POS, 0.74)
	parent.add_child(stele)
	var plaque := HD2DLib.make_color_box(Vector3(0.82, 1.05, 0.04), Color(0.84, 0.68, 0.28), 0.42, Color(0.92, 0.76, 0.30), 0.32, 0.48)
	plaque.position = to_3d(MapData.TABLET_POS, 0.78) + Vector3(0.0, 0.0, 0.10)
	parent.add_child(plaque)

	_add_rubble(parent, [Vector2(1148, 756)])

	if assets_ref != null:
		_add_wall_braziers(parent, assets_ref, [Vector2(1184, 162), Vector2(1384, 162)])

		var ped_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_pedestal.png"), "prop_shrine_pedestal.png", 0.058, true, 0.16, true, true, 0.44, 0.28)
		ped_spr.position = to_3d(MapData.PEDESTAL_POS, 0.0)
		parent.add_child(ped_spr)

		var key_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_key_relic.png", "icon_shrine_key.png"), "prop_shrine_key_relic.png", 0.046, false, 0.58)
		key_spr.position = to_3d(MapData.PEDESTAL_POS, 1.18)
		key_spr.visible = not GameState.boy_heverlee_relic_found
		parent.add_child(key_spr)
		var key_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.PEDESTAL_POS, 1.28), 0.64, Color(1.0, 0.86, 0.34), 0.36)
		key_halo.visible = not GameState.boy_heverlee_relic_found
		parent.add_child(key_halo)
		handles["key_spr"] = key_spr
		handles["key_halo"] = key_halo

	var motes := HD2DLib.make_ember_particles(Vector3(4.8, 1.4, 6.5), 14)
	motes.position = to_3d(Vector2(1299.0, 480.0), 0.8)
	parent.add_child(motes)
	parent.add_child(HD2DLib.make_god_ray_beam(to_3d(MapData.PEDESTAL_POS + Vector2(0, 16), 1.85), 4.6, 1.25, Color(1.0, 0.88, 0.52, 0.14), Vector3(-24.0, -10.0, 0.0)))
	var escape_ray := HD2DLib.make_god_ray_beam(to_3d(MapData.BACK_STAIRS_RECT.get_center(), 1.5), 3.8, 1.15, Color(0.92, 0.96, 1.0, 0.16), Vector3(-22.0, -28.0, 0.0))
	escape_ray.visible = GameState.boy_heverlee_relic_found
	parent.add_child(escape_ray)
	handles["escape_ray"] = escape_ray


static func _add_ground_slab_chasm(root: Node3D) -> void:
	_add_box_at_rect(root, MapData.CHASM_RECT, -1.65, 0.45, TEX_PEAT, 0.55, Color(0.22, 0.26, 0.30))
	_add_box_at_rect(root, Rect2(MapData.CHASM_RECT.position.x - 4, MapData.CHASM_RECT.position.y, 8, MapData.CHASM_RECT.size.y), -1.35, 1.32, TEX_ROCK, 0.55, Color(0.38, 0.42, 0.44))
	_add_box_at_rect(root, Rect2(MapData.CHASM_RECT.end.x - 4, MapData.CHASM_RECT.position.y, 8, MapData.CHASM_RECT.size.y), -1.35, 1.32, TEX_ROCK, 0.55, Color(0.38, 0.42, 0.44))

	var water := HD2DLib.make_water_plane(
		Vector2(MapData.CHASM_RECT.size.x / PX_PER_M, MapData.CHASM_RECT.size.y / PX_PER_M),
		Color(0.03, 0.11, 0.20),
		Color(0.10, 0.25, 0.38),
		Color(0.36, 0.56, 0.68)
	)
	water.position = to_3d(MapData.CHASM_RECT.get_center(), WATER_Y)
	root.add_child(water)

	var sluice_frame := _add_box_at_rect(root, Rect2(786, 146, 72, 16), 0.15, 1.65, TEX_BASALT, 0.72, Color(0.62, 0.64, 0.72))
	sluice_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fall_mat := StandardMaterial3D.new()
	fall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fall_mat.albedo_color = Color(0.46, 0.72, 0.88, 0.62)
	fall_mat.emission_enabled = true
	fall_mat.emission = Color(0.30, 0.58, 0.78)
	fall_mat.emission_energy_multiplier = 0.55
	var fall_mesh := BoxMesh.new()
	fall_mesh.size = Vector3(1.15, 2.25, 0.14)
	var fall_mi := MeshInstance3D.new()
	fall_mi.mesh = fall_mesh
	fall_mi.material_override = fall_mat
	fall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall_mi.position = to_3d(MapData.WATERFALL_POS, 0.30)
	root.add_child(fall_mi)

	var foam := HD2DLib.make_soft_glow_halo(to_3d(MapData.WATERFALL_POS + Vector2(0, 14), WATER_Y + 0.08), 1.35, Color(0.62, 0.86, 0.98), 0.38)
	root.add_child(foam)
