extends RefCounted

## Sculpted 3D Medieval Hanseatic Merchant Cog (*De Zwaan*) builder for Port of Bruges.
## Sails southward (+Z) with a pointed clinker prow, white-and-gold Swan figurehead,
## crenellated raised sterncastle (-Z) with lit cabin windows & stern lantern,
## planked walkable waist deck (y = DECK_Y), wind-billowing curved ArrayMesh sail
## with Hanseatic heraldry, standing shroud/ratline rigging, and fluttering pennant.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_SAIL := "res://assets/hd2d/textures/tex_sail_canvas.png"
const TEX_IRON := "res://assets/hd2d/textures/tex_wrought_iron.png"

const DECK_LOCAL_Y := 0.96  # WATER_Y + 0.08 + 0.96 == DECK_Y


static func build_merchant_cog(
	root: Node3D,
	region_ref,
	handles: Dictionary,
	px_per_m: float,
	water_y: float,
	to_3d_fn: Callable
) -> void:
	var ship := Node3D.new()
	ship.name = "MerchantCogDeZwaan"
	var spos: Vector2 = region_ref.ship_pos if region_ref != null else Vector2(150, 460)
	ship.position = to_3d_fn.call(spos, water_y + 0.08)
	root.add_child(ship)

	_build_sculpted_hull(ship)
	_build_waist_deck_and_bulwarks(ship, px_per_m, handles)
	_build_sterncastle(ship, handles)
	_build_forecastle_and_swan(ship)
	_build_mast_rigging_and_sail(ship, handles)

	# Detailed railed oak gangplank bridging wharf and starboard boarding gate
	var gangplank := _build_gangplank(to_3d_fn)
	gangplank.visible = bool(region_ref.gangplank_deployed) if region_ref != null else false
	root.add_child(gangplank)

	# Braided hemp mooring hawser between bow/quarter cleat and northern wharf bollard
	var moor_line := HD2DLib.make_color_box(Vector3(0.065, 0.065, 1.0), Color(0.76, 0.62, 0.36), 0.88)
	moor_line.name = "MooringHawser"
	moor_line.visible = GameState.ship_moored
	root.add_child(moor_line)

	handles["ship"] = ship
	handles["gangplank"] = gangplank
	handles["ship_moor_line"] = moor_line


static func _hull_half_beam(t_z: float) -> float:
	# t_z in [0..1]: 0.0 = stern (-2.85), 0.52 = midships, 1.0 = sharp prow (+3.05)
	if t_z <= 0.14:
		return lerpf(0.86, 1.18, t_z / 0.14)
	if t_z <= 0.58:
		var u := (t_z - 0.14) / 0.44
		return 1.18 + sin(u * PI * 0.5) * 0.16
	var bow_u := (t_z - 0.58) / 0.42
	return lerpf(1.34, 0.035, pow(bow_u, 1.32))


static func _hull_sheer_lift(t_z: float) -> float:
	# Classic upward medieval cog sheer curve at stern and bow
	var centered := (t_z - 0.48) * 2.0
	return centered * centered * 0.34


static func _build_curved_hull_strakes(y_min_frac: float, y_max_frac: float, mat: Material, is_tarred: bool) -> MeshInstance3D:
	var z_steps := 14
	var u_steps := 10
	var z_start := -2.84
	var z_end := 3.06

	var rings: Array = []
	for iz in range(z_steps + 1):
		var tz := float(iz) / float(z_steps)
		var z := lerpf(z_start, z_end, tz)
		var hb := _hull_half_beam(tz)
		var sheer := _hull_sheer_lift(tz)
		var y_bot := -0.16 + sheer * 0.32
		var y_top := 1.24 + sheer
		var row: Array = []
		for iu in range(u_steps + 1):
			var s := (float(iu) / float(u_steps)) * 2.0 - 1.0  # -1 port -> 0 keel -> +1 starboard
			var abs_s := absf(s)
			var flare := 1.0 - pow(1.0 - abs_s, 2.2)
			var x := signf(s) * hb * flare
			var prof_y := pow(abs_s, 1.85)
			var y_raw := lerpf(y_bot, y_top, lerpf(y_min_frac, y_max_frac, prof_y))
			if is_tarred:
				y_raw = lerpf(y_bot, lerpf(y_bot, y_top, 0.52), prof_y)
			else:
				y_raw = lerpf(lerpf(y_bot, y_top, 0.48), y_top, prof_y)
			row.append(Vector3(x, y_raw, z))
		rings.append(row)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for iz in range(z_steps):
		var tz0 := float(iz) / float(z_steps)
		var tz1 := float(iz + 1) / float(z_steps)
		var r0: Array = rings[iz]
		var r1: Array = rings[iz + 1]
		for iu in range(u_steps):
			var v0: float = float(iu) / float(u_steps)
			var v1: float = float(iu + 1) / float(u_steps)
			var p00: Vector3 = r0[iu]
			var p01: Vector3 = r0[iu + 1]
			var p10: Vector3 = r1[iu]
			var p11: Vector3 = r1[iu + 1]

			var uv00 := Vector2(tz0 * 3.8, v0 * 1.4)
			var uv01 := Vector2(tz0 * 3.8, v1 * 1.4)
			var uv10 := Vector2(tz1 * 3.8, v0 * 1.4)
			var uv11 := Vector2(tz1 * 3.8, v1 * 1.4)

			# CCW outward-facing winding: (p01 - p00) x (p10 - p00) faces outward
			st.set_uv(uv00)
			st.add_vertex(p00)
			st.set_uv(uv01)
			st.add_vertex(p01)
			st.set_uv(uv10)
			st.add_vertex(p10)

			st.set_uv(uv01)
			st.add_vertex(p01)
			st.set_uv(uv11)
			st.add_vertex(p11)
			st.set_uv(uv10)
			st.add_vertex(p10)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


static func _build_sculpted_hull(ship: Node3D) -> void:
	var hull_tar_mat := HD2DLib.make_surface_material(TEX_TIMBER, 1.0, 0.86, Color(0.58, 0.46, 0.38), false)
	var hull_oak_mat := HD2DLib.make_surface_material(TEX_OAK, 1.0, 0.82, Color(0.84, 0.68, 0.48), false)
	hull_tar_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hull_oak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var lower_hull := _build_curved_hull_strakes(0.0, 0.52, hull_tar_mat, true)
	lower_hull.name = "TarredLowerHull"
	ship.add_child(lower_hull)

	var upper_hull := _build_curved_hull_strakes(0.48, 1.0, hull_oak_mat, false)
	upper_hull.name = "ClinkerUpperHull"
	ship.add_child(upper_hull)

	# Heavy oak keel beam & curved prow stempost
	var keel_beam := HD2DLib.make_textured_box(Vector3(0.22, 0.34, 5.45), TEX_TIMBER, 0.60, 0.90, Color(0.55, 0.44, 0.36))
	keel_beam.position = Vector3(0.0, -0.05, 0.05)
	ship.add_child(keel_beam)

	var stem_post := HD2DLib.make_textured_box(Vector3(0.20, 1.65, 0.28), TEX_TIMBER, 0.65, 0.88, Color(0.62, 0.48, 0.36))
	stem_post.position = Vector3(0.0, 0.82, 2.98)
	stem_post.rotation_degrees.x = -24.0
	ship.add_child(stem_post)

	# Rubbing strake wales along port and starboard flanks
	for side_val in [-1.0, 1.0]:
		var side_s := float(side_val)
		for seg_i in range(5):
			var tz0 := 0.10 + float(seg_i) * 0.175
			var tz1 := tz0 + 0.18
			var z0 := lerpf(-2.84, 3.06, tz0)
			var z1 := lerpf(-2.84, 3.06, tz1)
			var x0: float = side_s * _hull_half_beam(tz0)
			var x1: float = side_s * _hull_half_beam(tz1)
			var y0 := 0.80 + _hull_sheer_lift(tz0) * 0.85
			var y1 := 0.80 + _hull_sheer_lift(tz1) * 0.85
			var p0 := Vector3(x0, y0, z0)
			var p1 := Vector3(x1, y1, z1)
			var wale := _make_beam_between(p0, p1, 0.09, Color(0.24, 0.16, 0.11), 0.86)
			ship.add_child(wale)

	# Stern transom closing wall & hung oak rudder + tiller arm (-Z stern)
	var stern_wall := HD2DLib.make_textured_box(Vector3(1.68, 1.28, 0.18), TEX_TIMBER, 0.62, 0.88, Color(0.72, 0.56, 0.42))
	stern_wall.position = Vector3(0.0, 0.68, -2.76)
	ship.add_child(stern_wall)

	var rudder := HD2DLib.make_textured_box(Vector3(0.11, 1.48, 0.56), TEX_TIMBER, 0.70, 0.86, Color(0.64, 0.48, 0.34))
	rudder.position = Vector3(0.0, 0.48, -3.08)
	ship.add_child(rudder)
	for pint_y in [0.15, 0.62, 1.05]:
		var strap := HD2DLib.make_color_box(Vector3(0.14, 0.06, 0.34), Color(0.18, 0.18, 0.21), 0.48, Color.BLACK, 0.0, 0.65)
		strap.position = Vector3(0.0, pint_y, -2.96)
		ship.add_child(strap)
	var tiller := HD2DLib.make_textured_box(Vector3(0.09, 0.09, 0.78), TEX_OAK, 0.75, 0.82, Color(0.92, 0.76, 0.52))
	tiller.position = Vector3(0.0, 1.32, -2.72)
	tiller.rotation_degrees.x = -12.0
	ship.add_child(tiller)


static func _build_waist_deck_and_bulwarks(ship: Node3D, px_per_m: float, handles: Dictionary) -> void:
	# Planked walkable waist deck (y_top = DECK_LOCAL_Y = 0.96 -> world DECK_Y)
	var main_deck := HD2DLib.make_textured_box(Vector3(2.38, 0.14, 3.65), TEX_OAK, 0.78, 0.84, Color(0.95, 0.84, 0.68))
	main_deck.position = Vector3(0.0, DECK_LOCAL_Y - 0.07, 0.06)
	ship.add_child(main_deck)

	# Forward tapered deck infill under forecastle edge
	var fwd_deck := HD2DLib.make_textured_box(Vector3(1.66, 0.14, 0.96), TEX_OAK, 0.78, 0.84, Color(0.92, 0.80, 0.64))
	fwd_deck.position = Vector3(0.0, DECK_LOCAL_Y - 0.07, 2.15)
	ship.add_child(fwd_deck)

	# Port & starboard waist bulwarks + dark timber caprails (with starboard boarding gap for gangplank)
	var bulwark_specs: Array[Vector4] = [
		Vector4(-1.21, 0.06, 0.12, 3.40),   # Port full waist bulwark
		Vector4(1.21, -0.78, 0.12, 1.66),   # Starboard aft half (before gangplank gate)
		Vector4(1.21, 1.28, 0.12, 0.94),    # Starboard forward half (after gangplank gate)
	]
	for b: Vector4 in bulwark_specs:
		var bw := HD2DLib.make_textured_box(Vector3(b.z, 0.44, b.w), TEX_TIMBER, 0.72, 0.86, Color(0.76, 0.60, 0.44))
		bw.position = Vector3(b.x, DECK_LOCAL_Y + 0.22, b.y)
		ship.add_child(bw)
		var cap := HD2DLib.make_textured_box(Vector3(0.18, 0.08, b.w + 0.06), TEX_OAK, 0.80, 0.80, Color(0.56, 0.40, 0.26))
		cap.position = Vector3(b.x, DECK_LOCAL_Y + 0.46, b.y)
		ship.add_child(cap)
		var knee_count := maxi(2, int(round(b.w / 0.85)))
		for ki in range(knee_count):
			var kz: float = b.y - b.w * 0.40 + (b.w * 0.80) * (float(ki) / float(maxi(1, knee_count - 1)))
			var knee := HD2DLib.make_textured_box(Vector3(0.11, 0.42, 0.09), TEX_TIMBER, 0.80, 0.88, Color(0.54, 0.40, 0.28))
			knee.position = Vector3(b.x - signf(b.x) * 0.09, DECK_LOCAL_Y + 0.21, kz)
			ship.add_child(knee)

	# Recessed iron-grated cargo hatch (low profile along port midships)
	var hatch_frame := HD2DLib.make_textured_box(Vector3(0.84, 0.07, 0.92), TEX_TIMBER, 0.85, 0.88, Color(0.56, 0.42, 0.30))
	hatch_frame.position = Vector3(-0.56, DECK_LOCAL_Y + 0.035, 0.14)
	ship.add_child(hatch_frame)
	var hatch_well := HD2DLib.make_color_box(Vector3(0.68, 0.05, 0.76), Color(0.08, 0.07, 0.08), 0.92)
	hatch_well.position = Vector3(-0.56, DECK_LOCAL_Y + 0.05, 0.14)
	ship.add_child(hatch_well)
	for gi in [-0.22, 0.0, 0.22]:
		var slat := HD2DLib.make_color_box(Vector3(0.68, 0.025, 0.055), Color(0.28, 0.22, 0.18), 0.84)
		slat.position = Vector3(-0.56, DECK_LOCAL_Y + 0.072, 0.14 + gi)
		ship.add_child(slat)

	# Oak Mooring Cleat matching ship_bollard interactable (ship_pos + Vector2(30, -52))
	var cleat_base := HD2DLib.make_textured_box(Vector3(0.16, 0.22, 0.16), TEX_OAK, 0.85, 0.86, Color(0.66, 0.48, 0.32))
	cleat_base.position = Vector3(0.84, DECK_LOCAL_Y + 0.11, -1.08)
	ship.add_child(cleat_base)
	var cleat_horn := HD2DLib.make_textured_box(Vector3(0.14, 0.08, 0.40), TEX_OAK, 0.85, 0.82, Color(0.82, 0.64, 0.40))
	cleat_horn.position = Vector3(0.84, DECK_LOCAL_Y + 0.24, -1.08)
	ship.add_child(cleat_horn)

	# Lashed deck barrels & rope coils along port rail (away from walk line)
	for bz in [-1.05, -0.62]:
		var barrel := HD2DLib.make_textured_cylinder(0.20, 0.18, 0.48, TEX_OAK, 0.82, 0.84, Color(0.86, 0.68, 0.46))
		barrel.position = Vector3(-0.96, DECK_LOCAL_Y + 0.24, bz)
		ship.add_child(barrel)
		for hy in [-0.14, 0.14]:
			var hoop := _make_color_cylinder(0.208, 0.208, 0.035, Color(0.19, 0.20, 0.22), 0.45, 0.65)
			hoop.position = Vector3(-0.96, DECK_LOCAL_Y + 0.24 + hy, bz)
			ship.add_child(hoop)

	# Brass ship's bell in small belfry near forecastle step
	var belfry_l := HD2DLib.make_textured_box(Vector3(0.07, 0.46, 0.07), TEX_TIMBER, 0.80, 0.86)
	belfry_l.position = Vector3(-0.62, DECK_LOCAL_Y + 0.23, 1.68)
	ship.add_child(belfry_l)
	var belfry_r := HD2DLib.make_textured_box(Vector3(0.07, 0.46, 0.07), TEX_TIMBER, 0.80, 0.86)
	belfry_r.position = Vector3(-0.34, DECK_LOCAL_Y + 0.23, 1.68)
	ship.add_child(belfry_r)
	var belfry_top := HD2DLib.make_textured_box(Vector3(0.38, 0.08, 0.14), TEX_TIMBER, 0.80, 0.86)
	belfry_top.position = Vector3(-0.48, DECK_LOCAL_Y + 0.47, 1.68)
	ship.add_child(belfry_top)
	var brass_bell := _make_color_cylinder(0.06, 0.10, 0.14, Color(0.88, 0.72, 0.30), 0.34, 0.78)
	brass_bell.position = Vector3(-0.48, DECK_LOCAL_Y + 0.34, 1.68)
	ship.add_child(brass_bell)

	# Detailed iron-strapped Salt-Herring Cargo Crate (removable quest prop)
	var ship_crate := Node3D.new()
	ship_crate.name = "SaltHerringCargoCrate"
	ship_crate.position = Vector3(-20.0 / px_per_m, DECK_LOCAL_Y, 44.0 / px_per_m)
	var c_body := HD2DLib.make_textured_box(Vector3(0.56, 0.50, 0.56), TEX_OAK, 0.88, 0.86, Color(0.95, 0.82, 0.62))
	c_body.position = Vector3(0.0, 0.25, 0.0)
	ship_crate.add_child(c_body)
	for band_y in [0.10, 0.40]:
		var strap := HD2DLib.make_color_box(Vector3(0.585, 0.045, 0.585), Color(0.18, 0.19, 0.22), 0.48, Color.BLACK, 0.0, 0.65)
		strap.position = Vector3(0.0, band_y, 0.0)
		ship_crate.add_child(strap)
	var diag := HD2DLib.make_textured_box(Vector3(0.58, 0.07, 0.66), TEX_TIMBER, 0.85, 0.86, Color(0.68, 0.50, 0.34))
	diag.position = Vector3(0.0, 0.25, 0.0)
	diag.rotation_degrees.x = 38.0
	ship_crate.add_child(diag)
	ship.add_child(ship_crate)
	handles["ship_crate"] = ship_crate


static func _build_sterncastle(ship: Node3D, handles: Dictionary) -> void:
	# Aft raised fighting/command castle (-Z, z = -2.80..-1.62)
	var cabin := HD2DLib.make_textured_box(Vector3(2.12, 1.06, 1.18), TEX_TIMBER, 0.72, 0.86, Color(0.76, 0.58, 0.42))
	cabin.position = Vector3(0.0, DECK_LOCAL_Y + 0.53, -2.20)
	ship.add_child(cabin)

	# Upper poop deck overhanging cabin slightly with notched crenellations
	var poop_deck := HD2DLib.make_textured_box(Vector3(2.28, 0.14, 1.32), TEX_OAK, 0.80, 0.84, Color(0.90, 0.76, 0.58))
	poop_deck.position = Vector3(0.0, DECK_LOCAL_Y + 1.12, -2.22)
	ship.add_child(poop_deck)

	var parapet_y := DECK_LOCAL_Y + 1.34
	# Aft & side merlons (crenellated battlements)
	for mx in [-0.94, -0.47, 0.0, 0.47, 0.94]:
		var merlon := HD2DLib.make_textured_box(Vector3(0.32, 0.34, 0.12), TEX_TIMBER, 0.78, 0.86, Color(0.70, 0.52, 0.36))
		merlon.position = Vector3(mx, parapet_y, -2.82)
		ship.add_child(merlon)
	for side_x in [-1.08, 1.08]:
		for mz in [-2.60, -2.14, -1.72]:
			var s_merlon := HD2DLib.make_textured_box(Vector3(0.12, 0.34, 0.30), TEX_TIMBER, 0.78, 0.86, Color(0.70, 0.52, 0.36))
			s_merlon.position = Vector3(side_x, parapet_y, mz)
			ship.add_child(s_merlon)

	# Recessed oak cabin door facing waist deck (+Z face of cabin at z = -1.60)
	var door := HD2DLib.make_textured_box(Vector3(0.56, 0.86, 0.08), TEX_OAK, 0.78, 0.84, Color(0.56, 0.38, 0.24))
	door.position = Vector3(0.0, DECK_LOCAL_Y + 0.45, -1.58)
	ship.add_child(door)
	var door_arch := HD2DLib.make_textured_box(Vector3(0.70, 0.12, 0.14), TEX_TIMBER, 0.80, 0.88, Color(0.42, 0.30, 0.20))
	door_arch.position = Vector3(0.0, DECK_LOCAL_Y + 0.91, -1.58)
	ship.add_child(door_arch)

	# Companionway steps down from poop deck to waist deck (port & starboard flanks)
	for sx in [-0.76, 0.76]:
		for st_i in range(4):
			var u := float(st_i) / 3.0
			var step_b := HD2DLib.make_textured_box(Vector3(0.36, 0.09, 0.22), TEX_OAK, 0.85, 0.86, Color(0.86, 0.72, 0.52))
			step_b.position = Vector3(sx, DECK_LOCAL_Y + 0.22 + u * 0.72, -1.16 - u * 0.40)
			ship.add_child(step_b)

	# Glowing diamond-leaded amber stern cabin windows (aft transom + starboard side)
	var cabin_glass_mat := BuildingComposer._get_leaded_glass_mat(Color(1.0, 0.74, 0.30), 1.20)
	for wx in [-0.58, 0.58]:
		var win_frame := HD2DLib.make_textured_box(Vector3(0.36, 0.36, 0.08), TEX_TIMBER, 1.1, 0.84)
		win_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		win_frame.position = Vector3(wx, DECK_LOCAL_Y + 0.58, -2.79)
		ship.add_child(win_frame)
		var win_glow := MeshInstance3D.new()
		win_glow.mesh = MeshBatcher.make_uv_box_mesh(Vector3(0.26, 0.26, 0.10), 1.65)
		win_glow.material_override = cabin_glass_mat
		win_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		win_glow.position = Vector3(wx, DECK_LOCAL_Y + 0.58, -2.79)
		ship.add_child(win_glow)

	var sb_win := HD2DLib.make_textured_box(Vector3(0.08, 0.32, 0.36), TEX_TIMBER, 1.1, 0.84)
	sb_win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb_win.position = Vector3(1.06, DECK_LOCAL_Y + 0.58, -2.22)
	ship.add_child(sb_win)
	var sb_glow := MeshInstance3D.new()
	sb_glow.mesh = MeshBatcher.make_uv_box_mesh(Vector3(0.10, 0.24, 0.26), 1.65)
	sb_glow.material_override = cabin_glass_mat
	sb_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb_glow.position = Vector3(1.06, DECK_LOCAL_Y + 0.58, -2.22)
	ship.add_child(sb_glow)

	# Hanging wrought-iron stern lantern + warm halo above starboard quarter
	var l_pos := Vector3(0.68, DECK_LOCAL_Y + 1.56, -2.74)
	var davit := HD2DLib.make_color_box(Vector3(0.07, 0.42, 0.07), Color(0.16, 0.16, 0.19), 0.52, Color.BLACK, 0.0, 0.65)
	davit.position = Vector3(l_pos.x, DECK_LOCAL_Y + 1.32, -2.74)
	ship.add_child(davit)
	var l_glass := HD2DLib.make_color_box(Vector3(0.16, 0.20, 0.16), Color(0.98, 0.78, 0.36), 0.22, Color(1.0, 0.76, 0.32), 1.85)
	l_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l_glass.position = l_pos
	ship.add_child(l_glass)
	var l_cap := HD2DLib.make_color_box(Vector3(0.24, 0.07, 0.24), Color(0.16, 0.16, 0.19), 0.52, Color.BLACK, 0.0, 0.65)
	l_cap.position = l_pos + Vector3(0.0, 0.12, 0.0)
	ship.add_child(l_cap)
	var l_halo := HD2DLib.make_soft_glow_halo(l_pos, 0.44, Color(1.0, 0.76, 0.32), 0.26)
	ship.add_child(l_halo)
	handles["ship_lantern_local"] = l_pos


static func _build_forecastle_and_swan(ship: Node3D) -> void:
	# Raised Forecastle (+Z bow, z = +1.74..+2.90)
	var fc_deck := HD2DLib.make_textured_box(Vector3(1.84, 0.14, 0.92), TEX_OAK, 0.80, 0.84, Color(0.90, 0.76, 0.58))
	fc_deck.position = Vector3(0.0, DECK_LOCAL_Y + 0.52, 2.08)
	ship.add_child(fc_deck)
	var fc_tip := HD2DLib.make_textured_box(Vector3(1.08, 0.14, 0.64), TEX_OAK, 0.80, 0.84, Color(0.88, 0.74, 0.56))
	fc_tip.position = Vector3(0.0, DECK_LOCAL_Y + 0.54, 2.66)
	ship.add_child(fc_tip)

	for fx in [-0.74, 0.74]:
		var strut := HD2DLib.make_textured_box(Vector3(0.14, 0.50, 0.14), TEX_TIMBER, 0.80, 0.86, Color(0.58, 0.44, 0.32))
		strut.position = Vector3(fx, DECK_LOCAL_Y + 0.24, 1.82)
		ship.add_child(strut)
		for fmz in [1.82, 2.28]:
			var f_merlon := HD2DLib.make_textured_box(Vector3(0.12, 0.26, 0.28), TEX_TIMBER, 0.78, 0.86, Color(0.70, 0.52, 0.36))
			f_merlon.position = Vector3(fx * 1.12, DECK_LOCAL_Y + 0.70, fmz)
			ship.add_child(f_merlon)

	# Heavy angled oak bowsprit projecting proudly south (+Z)
	var bowsprit := HD2DLib.make_textured_cylinder(0.075, 0.115, 2.10, TEX_OAK, 0.78, 0.84, Color(0.84, 0.66, 0.44))
	bowsprit.position = Vector3(0.0, DECK_LOCAL_Y + 0.96, 3.24)
	bowsprit.rotation_degrees.x = 68.0
	ship.add_child(bowsprit)
	var bobstay := _make_beam_between(Vector3(0.0, 0.86, 2.98), Vector3(0.0, DECK_LOCAL_Y + 1.24, 4.02), 0.032, Color(0.22, 0.20, 0.20), 0.75)
	ship.add_child(bobstay)

	# Carved white-and-gold Swan figurehead ("De Zwaan") perched beneath the bowsprit
	var swan := Node3D.new()
	swan.name = "SwanFigurehead"
	swan.position = Vector3(0.0, DECK_LOCAL_Y + 0.34, 2.94)
	var ivory := Color(0.96, 0.95, 0.91)
	var ivory_shade := Color(0.84, 0.84, 0.82)
	var royal_gold := Color(0.94, 0.76, 0.24)

	var chest := _make_color_cylinder(0.11, 0.15, 0.34, ivory, 0.56)
	chest.position = Vector3(0.0, 0.04, 0.16)
	chest.rotation_degrees.x = 46.0
	swan.add_child(chest)

	# Graceful S-curved swan neck + gold crown collar
	var neck_low := _make_color_cylinder(0.075, 0.105, 0.32, ivory, 0.54)
	neck_low.position = Vector3(0.0, 0.22, 0.32)
	neck_low.rotation_degrees.x = 22.0
	swan.add_child(neck_low)
	var neck_high := _make_color_cylinder(0.060, 0.078, 0.30, ivory, 0.52)
	neck_high.position = Vector3(0.0, 0.46, 0.37)
	neck_high.rotation_degrees.x = -16.0
	swan.add_child(neck_high)
	var gold_collar := _make_color_cylinder(0.072, 0.076, 0.045, royal_gold, 0.36, 0.72)
	gold_collar.position = Vector3(0.0, 0.39, 0.36)
	swan.add_child(gold_collar)

	var head := _make_color_cylinder(0.068, 0.072, 0.15, ivory, 0.50)
	head.position = Vector3(0.0, 0.60, 0.41)
	head.rotation_degrees.x = 76.0
	swan.add_child(head)
	var beak := _make_color_cylinder(0.015, 0.045, 0.15, royal_gold, 0.38, 0.55)
	beak.position = Vector3(0.0, 0.58, 0.54)
	beak.rotation_degrees.x = 96.0
	swan.add_child(beak)

	# Sleek swept folded swan wings hugging the prow cheeks
	for ws in [-1.0, 1.0]:
		var wing_upper := HD2DLib.make_color_box(Vector3(0.06, 0.18, 0.46), ivory, 0.58)
		wing_upper.position = Vector3(ws * 0.14, 0.14, -0.02)
		wing_upper.rotation_degrees = Vector3(18.0, ws * 16.0, ws * -10.0)
		swan.add_child(wing_upper)
		var wing_tip := HD2DLib.make_color_box(Vector3(0.045, 0.12, 0.34), ivory_shade, 0.62)
		wing_tip.position = Vector3(ws * 0.18, 0.22, -0.20)
		wing_tip.rotation_degrees = Vector3(26.0, ws * 20.0, ws * -14.0)
		swan.add_child(wing_tip)
	ship.add_child(swan)


static func _build_curved_sail_mesh(width: float, height: float, billow_depth: float) -> MeshInstance3D:
	var cols := 12
	var rows := 10
	var mat := HD2DLib.make_surface_material(TEX_SAIL, 1.0, 0.90, Color(0.98, 0.95, 0.88), false)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for iy in range(rows):
		var v0 := float(iy) / float(rows)
		var v1 := float(iy + 1) / float(rows)
		for ix in range(cols):
			var u0 := float(ix) / float(cols)
			var u1 := float(ix + 1) / float(cols)
			var p00 := _sail_pt(u0, v0, width, height, billow_depth)
			var p10 := _sail_pt(u1, v0, width, height, billow_depth)
			var p01 := _sail_pt(u0, v1, width, height, billow_depth)
			var p11 := _sail_pt(u1, v1, width, height, billow_depth)

			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)

			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


static func _sail_pt(u: float, v: float, width: float, height: float, billow_depth: float) -> Vector3:
	var x := (u - 0.5) * width * (1.0 - v * 0.06)
	var y := -v * height
	var bell_u := sin(u * PI)
	var bell_v := sin(v * PI)
	var z := bell_u * (0.14 + 0.86 * bell_v) * billow_depth
	return Vector3(x, y, z)


static func _build_sail_heraldry(width: float, height: float, billow_depth: float) -> MeshInstance3D:
	# Raised crimson Hanseatic cross emblem curved flush onto the sail front face
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.68, 0.14, 0.14)
	mat.roughness = 0.86
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	var strips: Array = [
		Rect2(0.455, 0.18, 0.09, 0.62),
		Rect2(0.28, 0.42, 0.44, 0.10),
	]
	for r: Rect2 in strips:
		var segs := 6
		for si in range(segs):
			var su0 := lerpf(r.position.x, r.end.x, float(si) / float(segs))
			var su1 := lerpf(r.position.x, r.end.x, float(si + 1) / float(segs))
			for sj in range(segs):
				var sv0 := lerpf(r.position.y, r.end.y, float(sj) / float(segs))
				var sv1 := lerpf(r.position.y, r.end.y, float(sj + 1) / float(segs))
				var off := Vector3(0.0, 0.0, 0.024)
				var q00 := _sail_pt(su0, sv0, width, height, billow_depth) + off
				var q10 := _sail_pt(su1, sv0, width, height, billow_depth) + off
				var q01 := _sail_pt(su0, sv1, width, height, billow_depth) + off
				var q11 := _sail_pt(su1, sv1, width, height, billow_depth) + off
				st.add_vertex(q00)
				st.add_vertex(q10)
				st.add_vertex(q01)
				st.add_vertex(q10)
				st.add_vertex(q11)
				st.add_vertex(q01)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_mast_rigging_and_sail(ship: Node3D, handles: Dictionary) -> void:
	var mast_z := -0.02
	var mast := HD2DLib.make_textured_cylinder(0.10, 0.15, 5.45, TEX_OAK, 0.72, 0.86, Color(0.80, 0.62, 0.40))
	mast.position = Vector3(0.0, DECK_LOCAL_Y + 2.72, mast_z)
	ship.add_child(mast)

	# Dark iron mast hoops
	for hy in [1.5, 2.4, 3.3, 4.2]:
		var band := _make_color_cylinder(0.145, 0.145, 0.06, Color(0.18, 0.19, 0.22), 0.45, 0.68)
		band.position = Vector3(0.0, DECK_LOCAL_Y + hy, mast_z)
		ship.add_child(band)

	# Circular Crow's Nest platform & vertical wooden basket slats
	var nest_y := DECK_LOCAL_Y + 4.35
	var nest_floor := HD2DLib.make_textured_cylinder(0.45, 0.36, 0.12, TEX_TIMBER, 0.80, 0.86, Color(0.70, 0.52, 0.36))
	nest_floor.position = Vector3(0.0, nest_y, mast_z)
	ship.add_child(nest_floor)
	var nest_rim := _make_color_cylinder(0.47, 0.44, 0.28, Color(0.48, 0.34, 0.22), 0.86)
	nest_rim.position = Vector3(0.0, nest_y + 0.18, mast_z)
	ship.add_child(nest_rim)

	# Yardarm at y = 4.62 above ship origin (sail pivot hangs straight down from yardarm!)
	var yard_y := 4.62
	var yard := HD2DLib.make_textured_cylinder(0.065, 0.085, 3.85, TEX_OAK, 0.75, 0.84, Color(0.78, 0.60, 0.40))
	yard.position = Vector3(0.0, yard_y, 0.12)
	yard.rotation_degrees.z = 90.0
	ship.add_child(yard)

	# Sail pivot anchored at yardarm so docked furling rolls neatly upward under the yard
	var sail_pivot := Node3D.new()
	sail_pivot.name = "CogMainSail"
	sail_pivot.position = Vector3(0.0, yard_y - 0.06, 0.14)
	var sail_mesh := _build_curved_sail_mesh(3.35, 2.75, 0.64)
	sail_pivot.add_child(sail_mesh)
	var heraldry := _build_sail_heraldry(3.35, 2.75, 0.64)
	sail_pivot.add_child(heraldry)
	ship.add_child(sail_pivot)
	handles["ship_sail"] = sail_pivot

	# Standing rigging: twin port & starboard shroud stays with ratlines + forestay + backstay
	var rope_col := Color(0.66, 0.54, 0.34)
	var shroud_top_y := nest_y - 0.06
	var shroud_bot_y := DECK_LOCAL_Y + 0.36
	for side_x in [-1.22, 1.22]:
		for sz_off in [-0.52, -0.02, 0.48]:
			var p_top := Vector3(side_x * 0.20, shroud_top_y, mast_z + sz_off * 0.22)
			var p_bot := Vector3(side_x, shroud_bot_y, mast_z + sz_off)
			ship.add_child(_make_beam_between(p_bot, p_top, 0.026, rope_col, 0.90))
		# Horizontal ratlines across forward & aft shroud stays
		for ri in range(1, 9):
			var frac := float(ri) / 9.0
			var pa := Vector3(lerpf(side_x, side_x * 0.20, frac), lerpf(shroud_bot_y, shroud_top_y, frac), mast_z + lerpf(-0.52, -0.11, frac))
			var pb := Vector3(lerpf(side_x, side_x * 0.20, frac), lerpf(shroud_bot_y, shroud_top_y, frac), mast_z + lerpf(0.48, 0.11, frac))
			ship.add_child(_make_beam_between(pa, pb, 0.018, rope_col, 0.92))

	# Forestay (masthead -> bowsprit) and Backstay (masthead -> sterncastle)
	ship.add_child(_make_beam_between(Vector3(0.0, shroud_top_y + 0.12, mast_z), Vector3(0.0, DECK_LOCAL_Y + 1.24, 3.96), 0.030, rope_col, 0.88))
	ship.add_child(_make_beam_between(Vector3(0.0, shroud_top_y + 0.12, mast_z), Vector3(0.0, DECK_LOCAL_Y + 1.18, -2.72), 0.030, rope_col, 0.88))

	# Animated crimson-and-gold forked masthead pennant
	var pennant_pivot := Node3D.new()
	pennant_pivot.name = "MastheadPennant"
	pennant_pivot.position = Vector3(0.0, DECK_LOCAL_Y + 5.26, mast_z)
	var pen_red := HD2DLib.make_color_box(Vector3(0.03, 0.26, 0.95), Color(0.78, 0.16, 0.16), 0.82)
	pen_red.position = Vector3(0.0, 0.0, -0.48)
	pennant_pivot.add_child(pen_red)
	var pen_gold := HD2DLib.make_color_box(Vector3(0.035, 0.10, 0.92), Color(0.94, 0.78, 0.26), 0.56)
	pen_gold.position = Vector3(0.0, 0.0, -0.48)
	pennant_pivot.add_child(pen_gold)
	ship.add_child(pennant_pivot)
	handles["ship_pennant"] = pennant_pivot


static func _build_gangplank(to_3d_fn: Callable) -> Node3D:
	var gp := Node3D.new()
	gp.name = "CogGangplank"
	gp.position = to_3d_fn.call(Vector2(236, 480), 0.18)
	var deck := HD2DLib.make_textured_box(Vector3(1.66, 0.10, 0.78), TEX_OAK, 0.80, 0.86, Color(0.88, 0.74, 0.54))
	gp.add_child(deck)
	for ci in range(5):
		var cx := -0.62 + float(ci) * 0.31
		var cleat := HD2DLib.make_textured_box(Vector3(0.07, 0.04, 0.74), TEX_TIMBER, 0.85, 0.88, Color(0.56, 0.42, 0.28))
		cleat.position = Vector3(cx, 0.06, 0.0)
		gp.add_child(cleat)
	for sz in [-0.36, 0.36]:
		for px in [-0.66, 0.66]:
			var post := HD2DLib.make_textured_box(Vector3(0.07, 0.46, 0.07), TEX_TIMBER, 0.82, 0.86)
			post.position = Vector3(px, 0.24, sz)
			gp.add_child(post)
		var rail := HD2DLib.make_color_box(Vector3(1.36, 0.04, 0.04), Color(0.74, 0.60, 0.36), 0.90)
		rail.position = Vector3(0.0, 0.43, sz)
		gp.add_child(rail)
	return gp


static func _make_color_cylinder(r_top: float, r_bot: float, height: float, col: Color, rough: float = 0.82, metal: float = 0.05) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


static func _make_beam_between(a: Vector3, b: Vector3, thickness: float, col: Color, rough: float = 0.86) -> MeshInstance3D:
	var dir := b - a
	var dist := maxf(0.04, dir.length())
	var mi := HD2DLib.make_color_box(Vector3(thickness, thickness, dist), col, rough)
	mi.position = (a + b) * 0.5
	var n := dir.normalized()
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	mi.basis = Basis.looking_at(n, up)
	return mi
