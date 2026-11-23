extends RefCounted

## Procedural 3D diorama builder for Frontier Wilds (`wilds`, 2880x2160).
## Converts the organic Whispering Pines woodland, sunken Gorge & Creek rivers,
## stone & timber bridges, Granite Escarpment cliff ridge, campfires, watchtower
## outpost, Obsidian Hollow, and 20 forest clearings into an Octopath-style HD-2D diorama.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1440.0, 1080.0)
const WATER_Y := -0.78

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_HARBOR_COBBLE := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"

const STONE_BRIDGE_RECT := Rect2(468, 254, 128, 114)
const TIMBER_BRIDGE_RECT := Rect2(480, 1286, 128, 114)


static func ground_y_at(p2d: Vector2) -> float:
	if STONE_BRIDGE_RECT.has_point(p2d) or TIMBER_BRIDGE_RECT.has_point(p2d):
		return 0.08
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.06, 0.10, 0.20),
		Color(0.18, 0.24, 0.34),
		Color(0.14, 0.18, 0.26),
		0.72,
		Color(0.84, 0.88, 0.98),
		0.0028
	)

	_build_base_terrain_and_horizon(root)
	_build_rivers_and_bridges(root, region_ref)
	_build_clearings_and_trails(root, region_ref)
	_build_escarpment_ridge(root, region_ref, assets_ref)
	_build_outpost_and_landmarks(root, region_ref, assets_ref, handles)
	_build_woodland_props_and_fires(root, region_ref, assets_ref, handles)
	return handles


static func _add_ground_slab(
	parent: Node3D,
	rect: Rect2,
	y_top: float,
	thickness: float,
	tex_path: String,
	uv_dens: float = 0.55,
	tint: Color = Color.WHITE
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90)
	if tint != Color.WHITE and m.material_override is StandardMaterial3D:
		var mat := (m.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = tint
		m.material_override = mat
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_base_terrain_and_horizon(root: Node3D) -> void:
	# Expansive pine-needle woodland base slab + ±1600px outer woodland surround
	var full_rect := Rect2(-1600.0, -1600.0, 2880.0 + 3200.0, 2160.0 + 3200.0)
	_add_ground_slab(root, full_rect, 0.0, 2.2, TEX_PINE_NEEDLES, 0.42, Color(0.88, 0.92, 0.86))

	# 3D treeline horizon ridges around the perimeter (no 2D horizon sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 62.0, 58.0, Color(0.08, 0.12, 0.16))


static func _build_spline_ribbon_mesh(pts: PackedVector2Array, width_px: float, y_val: float, uv_scale: float = 0.15) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if pts.size() < 2:
		return mesh
	var half_w: float = (width_px * 0.5) / PX_PER_M
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var accum_dist := 0.0
	for i in range(pts.size()):
		var p := pts[i]
		if i > 0:
			accum_dist += pts[i - 1].distance_to(p) / PX_PER_M
		var tangent := Vector2.ZERO
		if i > 0:
			tangent += (p - pts[i - 1]).normalized()
		if i < pts.size() - 1:
			tangent += (pts[i + 1] - p).normalized()
		tangent = Vector2.DOWN if tangent.length_squared() < 0.001 else tangent.normalized()
		var nrm2 := Vector2(-tangent.y, tangent.x)
		var c3 := to_3d(p, y_val)
		var off3 := Vector3(nrm2.x * half_w, 0.0, nrm2.y * half_w)

		verts.append(c3 - off3)
		verts.append(c3 + off3)
		norms.append(Vector3.UP)
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.0, accum_dist * uv_scale))
		uvs.append(Vector2(1.0, accum_dist * uv_scale))

		if i > 0:
			var base := (i - 1) * 2
			indices.append(base)
			indices.append(base + 2)
			indices.append(base + 1)
			indices.append(base + 1)
			indices.append(base + 2)
			indices.append(base + 3)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _build_rivers_and_bridges(root: Node3D, region_ref) -> void:
	if region_ref == null:
		return

	var water_mat := ShaderMaterial.new()
	water_mat.shader = load("res://assets/shaders/hd2d_fen_water.gdshader")
	water_mat.set_shader_parameter("deep_color", Color(0.04, 0.12, 0.22))
	water_mat.set_shader_parameter("crest_color", Color(0.14, 0.28, 0.42))
	water_mat.set_shader_parameter("foam_color", Color(0.42, 0.62, 0.74))

	var bed_mat := HD2DLib.make_surface_material(TEX_PEAT, 0.45, 0.94)

	for r_idx in range(2):
		var pts: PackedVector2Array = region_ref.gorge_river_pts if r_idx == 0 else region_ref.creek_river_pts
		if pts.size() < 2:
			continue
		var rw := 68.0 if r_idx == 0 else 58.0

		# Dark peat riverbed underneath
		var bed_mi := MeshInstance3D.new()
		bed_mi.mesh = _build_spline_ribbon_mesh(pts, rw + 18.0, WATER_Y - 0.18, 0.25)
		bed_mi.material_override = bed_mat
		bed_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bed_mi)

		# Animated shader water ribbon at WATER_Y = -0.78
		var water_mi := MeshInstance3D.new()
		water_mi.mesh = _build_spline_ribbon_mesh(pts, rw, WATER_Y, 0.12)
		water_mi.material_override = water_mat
		water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(water_mi)

	# Stone Causeway Bridge at Obsidian Hollow (468, 254, 128, 114)
	_add_ground_slab(root, STONE_BRIDGE_RECT, 0.08, 0.26, TEX_HARBOR_COBBLE, 0.68, Color(0.92, 0.92, 0.96))
	for px: float in [484.0, 578.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.44, 1.55, STONE_BRIDGE_RECT.size.y / PX_PER_M + 0.16), TEX_STONE, 0.72, 0.90)
		pier.position = to_3d(Vector2(px, STONE_BRIDGE_RECT.get_center().y), -0.70)
		root.add_child(pier)
	for py: float in [STONE_BRIDGE_RECT.position.y + 6.0, STONE_BRIDGE_RECT.end.y - 6.0]:
		var parapet := HD2DLib.make_textured_box(Vector3(STONE_BRIDGE_RECT.size.x / PX_PER_M, 0.36, 0.24), TEX_STONE, 0.78, 0.90)
		parapet.position = to_3d(Vector2(STONE_BRIDGE_RECT.get_center().x, py), 0.26)
		root.add_child(parapet)

	# Timber Footbridge at West Crossing (480, 1286, 128, 114)
	_add_ground_slab(root, TIMBER_BRIDGE_RECT, 0.08, 0.20, TEX_OAK, 0.72, Color(0.90, 0.84, 0.72))
	for px: float in [496.0, 592.0]:
		var tpier := HD2DLib.make_textured_box(Vector3(0.36, 1.50, TIMBER_BRIDGE_RECT.size.y / PX_PER_M + 0.10), TEX_TIMBER, 0.75, 0.90)
		tpier.position = to_3d(Vector2(px, TIMBER_BRIDGE_RECT.get_center().y), -0.68)
		root.add_child(tpier)
	for py: float in [TIMBER_BRIDGE_RECT.position.y + 6.0, TIMBER_BRIDGE_RECT.end.y - 6.0]:
		var rail := HD2DLib.make_textured_box(Vector3(TIMBER_BRIDGE_RECT.size.x / PX_PER_M, 0.28, 0.18), TEX_TIMBER, 0.80, 0.88)
		rail.position = to_3d(Vector2(TIMBER_BRIDGE_RECT.get_center().x, py), 0.22)
		root.add_child(rail)

	# Gorge & Creek Winch Crossing Stone/Timber Landing Pads
	_add_ground_slab(root, Rect2(390, 804, 230, 48), 0.014, 0.04, TEX_TIMBER, 0.75, Color(0.84, 0.76, 0.64))
	_add_ground_slab(root, Rect2(2126, 452, 48, 178), 0.014, 0.04, TEX_TIMBER, 0.75, Color(0.84, 0.76, 0.64))


static func _build_clearings_and_trails(root: Node3D, region_ref) -> void:
	if region_ref == null:
		return

	# 20 clearing discs/pads at y_top = 0.008 tinted by surface
	for cl: Dictionary in region_ref.clearings:
		var cpos: Vector2 = cl.get("pos", Vector2.ZERO)
		var rad_px: float = float(cl.get("r", 120.0))
		var surf: String = str(cl.get("surface", "needle"))
		var rad_m: float = (rad_px * 0.86) / PX_PER_M

		var tex_path := TEX_DIRT
		var tint := Color(0.92, 0.86, 0.78)
		match surf:
			"ash":
				tex_path = TEX_DIRT
				tint = Color(0.62, 0.60, 0.58)
			"moss":
				tex_path = TEX_MOSS
				tint = Color(0.76, 0.90, 0.74)
			"hollow":
				tex_path = TEX_PEAT
				tint = Color(0.46, 0.44, 0.48)
				rad_m = minf(rad_m, 78.0 / PX_PER_M)
			"frost":
				tex_path = TEX_STONE
				tint = Color(0.84, 0.94, 1.05)
			"cobble":
				tex_path = TEX_FLEMISH_COBBLE
				tint = Color(0.92, 0.92, 0.95)

		var disc := HD2DLib.make_textured_cylinder(rad_m, rad_m * 1.02, 0.02, tex_path, 0.55, 0.92)
		if disc.material_override is StandardMaterial3D:
			var mat := (disc.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.albedo_color = tint
			disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = to_3d(cpos, 0.008 - 0.01)
		root.add_child(disc)

	# Trail segments at y_top = 0.006
	var trail_mat := HD2DLib.make_surface_material(TEX_DIRT, 0.55, 0.92)
	for tr: Dictionary in region_ref.trail_polylines:
		var pts: PackedVector2Array = tr.get("pts", PackedVector2Array())
		var hw: float = float(tr.get("hw", 56.0))
		if pts.size() < 2:
			continue
		var t_mi := MeshInstance3D.new()
		t_mi.mesh = _build_spline_ribbon_mesh(pts, hw * 1.70, 0.006, 0.35)
		t_mi.material_override = trail_mat
		t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(t_mi)


static func _build_escarpment_ridge(root: Node3D, region_ref, assets_ref) -> void:
	if region_ref == null:
		return
	var rpts: PackedVector2Array = region_ref.ridge_pts
	for i in range(rpts.size() - 1):
		var a := rpts[i]
		var b := rpts[i + 1]
		var delta := b - a
		var slen := delta.length()
		if slen < 4.0:
			continue
		var seg_m := slen / PX_PER_M
		var wall := HD2DLib.make_textured_box(Vector3(seg_m + 0.35, 1.55, 1.15), TEX_STONE, 0.65, 0.92)
		wall.position = to_3d((a + b) * 0.5, 0.775)
		wall.rotation.y = -delta.angle()
		root.add_child(wall)

		var cap := HD2DLib.make_textured_box(Vector3(seg_m + 0.45, 0.26, 1.30), TEX_MOSS, 0.60, 0.90)
		cap.position = to_3d((a + b) * 0.5, 1.62)
		cap.rotation.y = -delta.angle()
		root.add_child(cap)

	if assets_ref != null:
		var rock_tex: Texture2D = assets_ref.get_tex("prop_cliff_rock.png")
		if rock_tex != null:
			for idx in range(region_ref.ridge_rocks.size()):
				if idx % 2 != 0:
					continue
				var rk: Dictionary = region_ref.ridge_rocks[idx]
				var rspr := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.048, true)
				rspr.flip_h = bool(rk.get("flip", false))
				rspr.position = to_3d(Vector2(rk["pos"]), 0.0)
				root.add_child(rspr)


static func _build_outpost_and_landmarks(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if region_ref == null:
		return
	var op: Vector2 = region_ref.OUTPOST_POS
	var out_rect := Rect2(op - Vector2(84, 96), Vector2(168, 86))

	# Watchtower Outpost Keep 3D facade
	var keep := Node3D.new()
	keep.name = "WatchtowerOutpost"
	keep.position = to_3d(out_rect.get_center(), 0.0)
	root.add_child(keep)

	var w: float = out_rect.size.x / PX_PER_M
	var d: float = out_rect.size.y / PX_PER_M
	var base := HD2DLib.make_textured_box(Vector3(w, 1.85, d), TEX_STONE, 0.65, 0.90)
	base.position = Vector3(0.0, 0.925, 0.0)
	keep.add_child(base)

	var upper := HD2DLib.make_textured_box(Vector3(w + 0.20, 1.45, d + 0.20), TEX_PLASTER, 0.62, 0.86)
	upper.position = Vector3(0.0, 2.55, 0.0)
	keep.add_child(upper)

	var roof := HD2DLib.make_textured_box(Vector3(w + 0.45, 0.85, d + 0.45), TEX_SLATE_ROOF, 0.68, 0.84)
	roof.position = Vector3(0.0, 3.65, 0.0)
	keep.add_child(roof)
	HD2DLib.add_landmark_turrets_and_buttresses(keep, Vector3(w, 3.3, d), TEX_STONE, TEX_SLATE_ROOF, 4, true)

	var door := HD2DLib.make_textured_box(Vector3(0.95, 1.48, 0.12), TEX_TIMBER, 0.85, 0.86)
	door.position = Vector3(0.0, 0.74, d * 0.5 + 0.02)
	keep.add_child(door)

	# Warm glowing watchtower windows
	for wx: float in [-w * 0.32, w * 0.32]:
		var win := HD2DLib.make_color_box(Vector3(0.46, 0.56, 0.05), Color(0.85, 0.58, 0.22), 0.28, Color(1.0, 0.74, 0.34), 1.9, 0.05)
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		win.position = Vector3(wx, 2.55, d * 0.5 + 0.12)
		keep.add_child(win)

	handles["outpost_light_pos"] = to_3d(op + Vector2(0, 24), 1.45)

	if assets_ref == null:
		return

	# Clue Tracks (upright 3D cairn/track marker)
	var claw_tex: Texture2D = assets_ref.get_tex("prop_claw_tracks.png", "prop_scorched_clue.png")
	if claw_tex != null:
		var claw_spr := HD2DLib.make_sprite3d(claw_tex, "prop_claw_tracks.png", 0.050, false)
		claw_spr.position = to_3d(region_ref.CLUE_TRACKS_POS, 0.02)
		root.add_child(claw_spr)

	# Ballista Wreck / Courier Cart (toggled in stage sync when has_forest_map changes)
	var cart_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_ballista_wreck.png", "prop_scorched_clue.png"), "prop_ballista_wreck.png", 0.056, true)
	cart_spr.position = to_3d(region_ref.CLUE_CART_POS, 0.0)
	root.add_child(cart_spr)
	handles["clue_cart_spr"] = cart_spr

	# Cairns & Two-Horn Boulder
	var cairn_tex: Texture2D = assets_ref.get_tex("prop_cairn_stone.png")
	if cairn_tex != null:
		for c_pt: Vector2 in [region_ref.CAIRN_1_POS + Vector2(-58, -56), region_ref.FIRE_BETA_POS + Vector2(68, -52), region_ref.FROST_DEAD_POS + Vector2(-30, -48)]:
			var cspr := HD2DLib.make_sprite3d(cairn_tex, "prop_cairn_stone.png", 0.052, true)
			cspr.position = to_3d(c_pt, 0.0)
			root.add_child(cspr)

	var rock_tex: Texture2D = assets_ref.get_tex("prop_cliff_rock.png")
	if rock_tex != null:
		var bh_pos: Vector2 = region_ref.BOULDER_2HORN_POS + Vector2(56, -54)
		var bh1 := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.062, true)
		bh1.position = to_3d(bh_pos + Vector2(-10, 0), 0.0)
		root.add_child(bh1)
		var bh2 := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.054, true)
		bh2.position = to_3d(bh_pos + Vector2(14, -4), 0.0)
		root.add_child(bh2)

	# Winch posts
	var winch_tex: Texture2D = assets_ref.get_tex("prop_winch_post.png")
	if winch_tex != null:
		for wpost: Vector2 in [region_ref.GORGE_WINCH_W, region_ref.GORGE_WINCH_E, region_ref.CREEK_WINCH_S, region_ref.CREEK_WINCH_N]:
			var wspr := HD2DLib.make_sprite3d(winch_tex, "prop_winch_post.png", 0.052, true)
			wspr.position = to_3d(wpost, 0.0)
			root.add_child(wspr)

	# Toggleable Brambles & Hollow Gate Storm-Roots
	var bramble_nodes: Dictionary = {}
	var br_tex: Texture2D = assets_ref.get_tex("prop_bramble_thicket_0.png", "prop_bramble_thicket.png")
	for b_info in [["bramble_west", region_ref.BRAMBLE_WEST_POS], ["bramble_shortcut", region_ref.BRAMBLE_SHORTCUT_POS]]:
		var bid: String = b_info[0]
		var bp: Vector2 = b_info[1]
		var b_grp := Node3D.new()
		b_grp.position = to_3d(bp, 0.0)
		for idx_b in range(3):
			var sub := HD2DLib.make_sprite3d(br_tex, "prop_bramble_thicket_0.png", 0.054, true)
			sub.position = Vector3(0.0, 0.0, float(idx_b - 1) * 0.72)
			sub.flip_h = (idx_b % 2 == 1)
			b_grp.add_child(sub)
		root.add_child(b_grp)
		bramble_nodes[bid] = b_grp
	handles["bramble_nodes"] = bramble_nodes

	var roots_tex: Texture2D = assets_ref.get_tex("prop_storm_roots.png", "prop_fallen_log.png")
	var hollow_spr := HD2DLib.make_sprite3d(roots_tex, "prop_storm_roots.png", 0.058, true)
	hollow_spr.position = to_3d(Vector2(532, 306), 0.08)
	root.add_child(hollow_spr)
	handles["hollow_gate_spr"] = hollow_spr


static func _build_woodland_props_and_fires(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if region_ref == null or assets_ref == null:
		return

	var pine_tex: Texture2D = assets_ref.get_tex("prop_pine_tree.png")
	var dark_tex: Texture2D = assets_ref.get_tex("prop_pine_dark.png", "prop_pine_tree.png")
	for tr: Dictionary in region_ref.forest_trees:
		var use_dark := bool(tr.get("dark", false))
		var tname := "prop_pine_dark.png" if use_dark else "prop_pine_tree.png"
		var sc: float = float(tr.get("scale", 1.0))
		var tspr := HD2DLib.make_sprite3d(dark_tex if use_dark else pine_tex, tname, 0.068 * sc, true)
		tspr.flip_h = bool(tr.get("flip", false))
		tspr.position = to_3d(Vector2(tr["pos"]), 0.0)
		root.add_child(tspr)

	var rock_tex: Texture2D = assets_ref.get_tex("prop_cliff_rock.png")
	if rock_tex != null:
		for rk: Dictionary in region_ref.forest_rocks:
			var sc: float = float(rk.get("scale", 1.0))
			var rspr := HD2DLib.make_sprite3d(rock_tex, "prop_cliff_rock.png", 0.048 * sc, true)
			rspr.position = to_3d(Vector2(rk["pos"]), 0.0)
			root.add_child(rspr)

	var log_tex: Texture2D = assets_ref.get_tex("prop_fallen_log.png")
	if log_tex != null:
		for lg: Dictionary in region_ref.forest_logs:
			var lspr := HD2DLib.make_sprite3d(log_tex, "prop_fallen_log.png", 0.048, true)
			lspr.flip_h = bool(lg.get("flip", false))
			lspr.position = to_3d(Vector2(lg["pos"]), 0.0)
			root.add_child(lspr)

	var fern_tex: Texture2D = assets_ref.get_tex("prop_fern_cluster.png")
	if fern_tex != null:
		for fn: Dictionary in region_ref.forest_ferns:
			var sc: float = float(fn.get("scale", 1.0))
			var fspr := HD2DLib.make_sprite3d(fern_tex, "prop_fern_cluster.png", 0.040 * sc, false)
			fspr.flip_h = bool(fn.get("flip", false))
			fspr.position = to_3d(Vector2(fn["pos"]), 0.0)
			root.add_child(fspr)

	# 3 Campfires (animated sprite + ember particles + soft halo + pooled light candidate, NO make_glow_bulb!)
	var fire_sprites: Array[Sprite3D] = []
	var fire_light_specs: Array = []
	var fire_positions: Array[Vector2] = [region_ref.FIRE_0_POS, region_ref.FIRE_ALPHA_POS, region_ref.FIRE_BETA_POS]
	for fi in range(fire_positions.size()):
		var fp := fire_positions[fi]
		var fspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_campfire_0.png"), "prop_campfire_0.png", 0.052, true, 0.35)
		fspr.position = to_3d(fp, 0.0)
		root.add_child(fspr)
		fire_sprites.append(fspr)

		var halo := HD2DLib.make_soft_glow_halo(to_3d(fp, 0.45), 1.15, Color(1.0, 0.58, 0.18), 0.26)
		root.add_child(halo)

		var embers := HD2DLib.make_ember_particles(Vector3(0.24, 0.20, 0.24), 24)
		embers.position = to_3d(fp, 0.35)
		root.add_child(embers)

		fire_light_specs.append({
			"pos": to_3d(fp, 0.85),
			"color": Color(1.0, 0.64, 0.26),
			"energy": 3.4,
			"range": 10.5,
			"attenuation": 1.4,
			"flicker_phase": float(fi) * 1.3,
			"flicker_amp": 0.12,
			"priority_bias": 2.4,
		})
	handles["fire_sprites"] = fire_sprites
	handles["fire_light_specs"] = fire_light_specs

	# Ambient woodland fireflies
	var ff := HD2DLib.make_firefly_particles(Vector3(24.0, 1.8, 18.0), 64)
	ff.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(ff)
