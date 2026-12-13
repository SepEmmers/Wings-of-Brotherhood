extends RefCounted

## Bespoke 3D Architectural Composer & Landmark Builder for The Grand Metropolis of Ghent.
## Eliminates all copy-pasted building boxes by:
##   1. Composing oriented 4-way buildings via HD2DBuildingComposer with arch_style-specific
##      silhouettes (bell/neck/stepped canal gables, jettied Patershol overhangs, market arcades,
##      manor twin-gables, foundry stacks, warehouse hoists, garrison merlons) and 46m micro-LOD.
##   2. Constructing 10 truly bespoke multi-part 3D landmarks (Gravensteen, Belfry w/ 3D bronze
##      bell & dragon weathervane, St. Bavo's Cathedral, Groot Vleeshuis, Crooked Loom Tavern,
##      Master Smith's Foundry, St. Elisabeth Beguinage, Ghent Vault, Guild-Pit Octagonal Arena,
##      Kraanlei Treadwheel Crane, plus a moored Scheldt Hanseatic River Cog).
##   3. Spanning Patershol alleys with 3D catenary cords & dyed wool/cloth banner panels.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const ShipBuilder := preload("res://scripts/hd2d/HD2DShipBuilder.gd")
const GhentMapData := preload("res://scripts/regions/GhentCityMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(2880.0, 2160.0)
const WATER_Y := -0.82
const MICRO_LOD_DIST := 46.0

const TEX_DIR := "res://assets/hd2d/textures/"
const TEX_STONE := TEX_DIR + "tex_weir_stone.png"
const TEX_LIMESTONE := TEX_DIR + "tex_limestone_ashlar.png"
const TEX_BRICK := TEX_DIR + "tex_flemish_brick.png"
const TEX_PLASTER := TEX_DIR + "tex_plaster_timber.png"
const TEX_WATTLE := TEX_DIR + "tex_wattle_plaster.png"
const TEX_TIMBER := TEX_DIR + "tex_dark_timber.png"
const TEX_OAK := TEX_DIR + "tex_oak_planks.png"
const TEX_CLAY_ROOF := TEX_DIR + "tex_clay_roof.png"
const TEX_SLATE_ROOF := TEX_DIR + "tex_slate_roof.png"
const TEX_THATCH := TEX_DIR + "tex_straw_thatch.png"
const TEX_SPEKLAGEN := TEX_DIR + "tex_louvain_speklagen.png"
const TEX_TRACERY := TEX_DIR + "tex_gothic_tracery.png"
const TEX_CANVAS := TEX_DIR + "tex_woven_canvas.png"
const TEX_IRON := TEX_DIR + "tex_wrought_iron.png"
const TEX_BARK := TEX_DIR + "tex_tree_bark.png"
const TEX_LEAF := TEX_DIR + "tex_leaf_canopy.png"
const TEX_DIRT := TEX_DIR + "tex_fen_dirt.png"
const TEX_GOLD := TEX_DIR + "tex_gold_hoard.png"


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func _facing_yaw(facing: String) -> float:
	match facing:
		"north": return PI
		"east": return PI * 0.5
		"west": return -PI * 0.5
		_: return 0.0


static func _resolve_wall_palette(palette: String) -> Dictionary:
	match palette:
		"gobertange_stone":
			return {"tex": TEX_LIMESTONE, "tint": Color(1.02, 0.98, 0.90), "ht": false}
		"speklagen":
			return {"tex": TEX_SPEKLAGEN, "tint": Color.WHITE, "ht": false}
		"tracery":
			return {"tex": TEX_TRACERY, "tint": Color(0.96, 0.95, 0.92), "ht": false}
		"soot_brick":
			return {"tex": TEX_BRICK, "tint": Color(0.74, 0.68, 0.66), "ht": false}
		"plaster_timber":
			return {"tex": TEX_WATTLE, "tint": Color(0.98, 0.94, 0.84), "ht": true}
		_:
			return {"tex": TEX_BRICK, "tint": Color.WHITE, "ht": false}


static func _resolve_roof_tex(roof_style: String, arch_style: String) -> String:
	if roof_style == "pitched" and (arch_style == "timber_cottage" or arch_style == "beguinage_almshouse"):
		return TEX_THATCH
	if roof_style in ["hipped_slate", "twin_gable", "dormer"]:
		return TEX_SLATE_ROOF
	if arch_style in ["canal_guild_bell", "manor_twin_gable", "scholar_cloister", "garrison_stone"]:
		return TEX_SLATE_ROOF
	return TEX_CLAY_ROOF


static func _micro_box(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, rough: float = 0.82, emit: Color = Color.BLACK, emit_e: float = 0.0, metal: float = 0.08) -> MeshInstance3D:
	var mi := HD2DLib.make_color_box(sz, col, rough, emit, emit_e, metal)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = MICRO_LOD_DIST
	parent.add_child(mi)
	return mi


static func _micro_tex_box(parent: Node3D, sz: Vector3, pos: Vector3, tex: String, uv_d: float = 0.80, tint: Color = Color.WHITE) -> MeshInstance3D:
	var mi := HD2DLib.make_textured_box(sz, tex, uv_d, 0.88, tint)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = MICRO_LOD_DIST
	parent.add_child(mi)
	return mi


static func _apply_micro_lod_recursive(node: Node) -> void:
	for ch: Node in node.get_children():
		if ch is MeshInstance3D:
			var mi: MeshInstance3D = ch as MeshInstance3D
			if mi.mesh != null:
				var sz: Vector3 = mi.mesh.get_aabb().size
				if maxf(sz.x, maxf(sz.y, sz.z)) <= 0.78:
					mi.visibility_range_end = MICRO_LOD_DIST
		_apply_micro_lod_recursive(ch)


static func _add_window(parent: Node3D, pos: Vector3, win_sz: Vector2, emit_col: Color, energy: float = 0.95, rot_y: float = 0.0) -> void:
	var wnode := Node3D.new()
	wnode.position = pos
	wnode.rotation.y = rot_y
	parent.add_child(wnode)

	var frame := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.14, win_sz.y + 0.14, 0.06), TEX_TIMBER, 0.95, 0.86)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.position = Vector3(0.0, 0.0, 0.025)
	wnode.add_child(frame)

	var glass := MeshInstance3D.new()
	glass.mesh = MeshBatcher.make_uv_box_mesh(Vector3(win_sz.x, win_sz.y, 0.03), 1.45)
	var pooled_col: Color = Color(1.0, 0.74, 0.34) if (emit_col.r >= 0.85 and emit_col.g >= 0.55) else emit_col
	var pooled_e: float = 0.65 if energy < 1.35 else 0.85
	glass.material_override = BuildingComposer._get_leaded_glass_mat(pooled_col, pooled_e)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = Vector3(0.0, 0.0, 0.055)
	wnode.add_child(glass)

	var vbar := HD2DLib.make_color_box(Vector3(0.045, win_sz.y + 0.02, 0.025), Color(0.15, 0.11, 0.08), 0.86)
	vbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vbar.position = Vector3(0.0, 0.0, 0.078)
	vbar.visibility_range_end = MICRO_LOD_DIST
	wnode.add_child(vbar)

	var hbar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.02, 0.045, 0.025), Color(0.15, 0.11, 0.08), 0.86)
	hbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hbar.position = Vector3(0.0, 0.0, 0.084)
	hbar.visibility_range_end = MICRO_LOD_DIST
	wnode.add_child(hbar)


static func _make_beam_between(a: Vector3, b: Vector3, thickness: float, col: Color, rough: float = 0.84) -> MeshInstance3D:
	var dir: Vector3 = b - a
	var dist: float = maxf(0.04, dir.length())
	var mi := HD2DLib.make_color_box(Vector3(thickness, thickness, dist), col, rough)
	mi.position = (a + b) * 0.5
	var n: Vector3 = dir / dist
	var up: Vector3 = Vector3.UP if absf(n.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	mi.basis = Basis.looking_at(n, up)
	return mi


# ==============================================================================
# 1. ORIENTED BUILDING DISPATCHER & ARCH_STYLE SILHOUETTE ACCENTS
# ==============================================================================

static func build_oriented_building(root: Node3D, b: Dictionary, handles: Dictionary) -> Node3D:
	var r: Rect2 = b["rect"]
	var arch_style: String = String(b.get("arch_style", "patershol_jettied"))
	var facing: String = String(b.get("facing", "south"))
	var stories: int = clampi(int(b.get("stories", 2)), 1, 4)
	var roof_style: String = String(b.get("roof_style", "stepped_center"))
	var wall_palette: String = String(b.get("wall_palette", "brick"))
	var has_hoist: bool = bool(b.get("hoist", false))
	var has_balcony: bool = bool(b.get("balcony", false))
	var has_ivy: bool = bool(b.get("ivy", false))
	var tname: String = String(b.get("tex", ""))
	var yaw: float = _facing_yaw(facing)

	var foot := Rect2(
		r.position.x + 12.0,
		r.position.y + r.size.y * 0.34,
		maxf(48.0, r.size.x - 24.0),
		maxf(44.0, r.size.y * 0.62)
	)
	var fw: float = foot.size.x / PX_PER_M
	var fd: float = foot.size.y / PX_PER_M
	var swap_xy: bool = (facing == "east" or facing == "west")
	var local_w: float = fd if swap_xy else fw
	var local_d: float = fw if swap_xy else fd
	var center3: Vector3 = to_3d(foot.get_center(), 0.0)

	# Route all 8 bespoke building landmarks directly to handcrafted multi-part 3D assemblies
	match arch_style:
		"landmark_gravensteen":
			return _build_landmark_gravensteen(root, center3, local_w, local_d, yaw)
		"landmark_belfry":
			return _build_landmark_belfry(root, center3, local_w, local_d, yaw, handles)
		"landmark_st_bavo":
			return _build_landmark_st_bavo(root, center3, local_w, local_d, yaw)
		"landmark_vleeshuis":
			return _build_landmark_vleeshuis(root, center3, local_w, local_d, yaw)
		"landmark_tavern":
			return _build_landmark_tavern(root, center3, local_w, local_d, yaw)
		"landmark_foundry":
			return _build_landmark_foundry(root, center3, local_w, local_d, yaw, handles)
		"landmark_beguinage":
			return _build_landmark_beguinage(root, center3, local_w, local_d, yaw)
		"landmark_vault":
			return _build_landmark_vault(root, center3, local_w, local_d, yaw)

	# Non-landmark buildings: oriented wrapper + HD2DBuildingComposer + arch_style silhouette features
	var wrapper := Node3D.new()
	wrapper.name = String(b.get("id", "GhentBuilding"))
	wrapper.position = center3
	wrapper.rotation.y = yaw
	root.add_child(wrapper)

	var pal: Dictionary = _resolve_wall_palette(wall_palette)
	var wall_tex: String = String(pal["tex"])
	var roof_tex: String = _resolve_roof_tex(roof_style, arch_style)
	var use_ht: bool = bool(pal["ht"]) or arch_style in ["patershol_jettied", "patershol_dyer_alley", "timber_cottage"]
	var wall_h: float = 1.82 if stories == 1 else (2.42 if stories == 2 else 3.08)
	var roof_h: float = 1.05 if stories == 1 else (1.32 if stories == 2 else 1.62)
	if arch_style.begins_with("canal_guild_"):
		wall_h += 0.34
		roof_h += 0.28
	var win_emit := Color(1.0, 0.56, 0.20) if arch_style == "foundry_shed" else Color(0.98, 0.74, 0.36)

	var composed := BuildingComposer.build(
		wrapper,
		Vector3.ZERO,
		local_w,
		wall_h,
		roof_h,
		local_d,
		tname,
		wall_tex,
		roof_tex,
		use_ht,
		win_emit
	)
	_apply_micro_lod_recursive(composed)

	# Add unmistakable arch_style-specific 3D architectural silhouettes
	var hoist_added := false
	match arch_style:
		"canal_guild_bell", "canal_guild_neck", "canal_guild_stepped":
			_accent_canal_guildhouse(wrapper, local_w, wall_h, roof_h, local_d, arch_style, wall_tex)
			hoist_added = true
		"patershol_jettied", "patershol_dyer_alley":
			_accent_patershol_jettied(wrapper, local_w, wall_h, roof_h, local_d, arch_style == "patershol_dyer_alley")
		"market_arcaded_shop":
			_accent_market_arcade(wrapper, local_w, wall_h, local_d)
		"timber_cottage", "beguinage_almshouse":
			_accent_cozy_cottage(wrapper, local_w, wall_h, roof_h, local_d, arch_style == "beguinage_almshouse")
		"manor_twin_gable", "scholar_cloister":
			_accent_manor_or_cloister(wrapper, local_w, wall_h, roof_h, local_d, arch_style == "scholar_cloister")
		"foundry_shed":
			_accent_foundry_shed(wrapper, local_w, wall_h, roof_h, local_d)
		"warehouse_hoist":
			_accent_warehouse_hoist(wrapper, local_w, wall_h, roof_h, local_d)
			hoist_added = true
		"garrison_stone":
			_accent_garrison_stone(wrapper, local_w, wall_h, local_d)

	if has_balcony and wall_h >= 2.2:
		_add_cantilevered_balcony(wrapper, local_w, wall_h, local_d)
	if has_hoist and not hoist_added:
		_add_attic_hoist_beam(wrapper, wall_h + roof_h * 0.72, local_d * 0.5)
	if has_ivy:
		_add_corner_ivy_clusters(wrapper, local_w, wall_h, local_d)

	return wrapper


static func _accent_canal_guildhouse(b: Node3D, w: float, wall_h: float, roof_h: float, d: float, style: String, wall_tex: String) -> void:
	var fz: float = d * 0.5
	var crown_tex: String = TEX_LIMESTONE if style != "canal_guild_stepped" else wall_tex
	# Tall dressed Gobertange sandstone front gable crown rising prominently above the Leie quay
	if style == "canal_guild_bell":
		var base_c := HD2DLib.make_textured_box(Vector3(w * 0.76, roof_h * 0.42, 0.34), crown_tex, 0.78, 0.88, Color(1.02, 0.98, 0.88))
		base_c.position = Vector3(0.0, wall_h + roof_h * 0.21, fz - 0.08)
		b.add_child(base_c)
		var mid_c := HD2DLib.make_textured_box(Vector3(w * 0.48, roof_h * 0.44, 0.34), crown_tex, 0.78, 0.88, Color(1.02, 0.98, 0.88))
		mid_c.position = Vector3(0.0, wall_h + roof_h * 0.62, fz - 0.08)
		b.add_child(mid_c)
		# Curved scroll volutes flanking the bell crown
		for sx: float in [-w * 0.30, w * 0.30]:
			var vol := HD2DLib.make_textured_cylinder(0.18, 0.24, 0.32, TEX_LIMESTONE, 0.80, 0.88, Color(1.04, 0.99, 0.90))
			vol.rotation.x = PI * 0.5
			vol.position = Vector3(sx, wall_h + roof_h * 0.48, fz - 0.06)
			b.add_child(vol)
	elif style == "canal_guild_neck":
		var neck := HD2DLib.make_textured_box(Vector3(w * 0.46, roof_h * 0.86, 0.36), crown_tex, 0.78, 0.88, Color(1.02, 0.96, 0.86))
		neck.position = Vector3(0.0, wall_h + roof_h * 0.43, fz - 0.08)
		b.add_child(neck)
		var ped := HD2DLib.make_textured_box(Vector3(w * 0.56, 0.22, 0.42), TEX_LIMESTONE, 0.82, 0.88, Color(1.04, 1.00, 0.90))
		ped.position = Vector3(0.0, wall_h + roof_h * 0.90, fz - 0.06)
		b.add_child(ped)
		for sx: float in [-w * 0.31, w * 0.31]:
			var claw := HD2DLib.make_textured_box(Vector3(0.24, roof_h * 0.36, 0.26), TEX_LIMESTONE, 0.82, 0.88)
			claw.position = Vector3(sx, wall_h + roof_h * 0.20, fz - 0.06)
			b.add_child(claw)
	else:
		# Tall 4-step Flemish crow-stepped riverfront gable
		for si in range(4):
			var sw: float = w * (0.86 - float(si) * 0.18)
			var sh: float = roof_h * 0.26
			var sy: float = wall_h + (float(si) + 0.5) * sh
			var step_b := HD2DLib.make_textured_box(Vector3(sw, sh, 0.34), crown_tex, 0.78, 0.88)
			step_b.position = Vector3(0.0, sy, fz - 0.08)
			b.add_child(step_b)
			var coping := HD2DLib.make_textured_box(Vector3(sw + 0.08, 0.08, 0.38), TEX_LIMESTONE, 0.84, 0.90)
			coping.position = Vector3(0.0, sy + sh * 0.5, fz - 0.08)
			b.add_child(coping)

	# Gilded apex finial crowning the waterfront gable
	var fin_post := _micro_box(b, Vector3(0.10, 0.46, 0.10), Vector3(0.0, wall_h + roof_h + 0.24, fz - 0.06), Color(0.94, 0.76, 0.26), 0.32, Color(0.96, 0.78, 0.28), 0.45, 0.82)
	fin_post.visibility_range_end = 68.0
	var fin_orb := _micro_box(b, Vector3(0.22, 0.22, 0.22), Vector3(0.0, wall_h + roof_h + 0.52, fz - 0.06), Color(1.0, 0.84, 0.32), 0.28, Color(1.0, 0.82, 0.30), 0.65, 0.88)
	fin_orb.rotation_degrees = Vector3(0.0, 45.0, 45.0)
	fin_orb.visibility_range_end = 68.0

	# Projecting Leie cargo hoist beam + pulley rope facing the river
	_add_attic_hoist_beam(b, wall_h + roof_h * 0.68, fz)


static func _accent_patershol_jettied(b: Node3D, w: float, wall_h: float, roof_h: float, d: float, is_dyer: bool) -> void:
	var fz: float = d * 0.5
	var jet_h: float = wall_h * 0.44
	var jet_y: float = wall_h - jet_h * 0.5
	# Overhanging cantilevered 2nd story jutting over the narrow Patershol lane
	var overhang := HD2DLib.make_textured_box(Vector3(w + 0.14, jet_h, 0.28), TEX_WATTLE, 0.62, 0.86, Color(0.96, 0.92, 0.82))
	overhang.position = Vector3(0.0, jet_y, fz + 0.10)
	b.add_child(overhang)
	var bressummer := HD2DLib.make_textured_box(Vector3(w + 0.18, 0.13, 0.32), TEX_TIMBER, 0.84, 0.88)
	bressummer.position = Vector3(0.0, jet_y - jet_h * 0.5, fz + 0.10)
	b.add_child(bressummer)
	# Dark timber corbel brackets supporting the jetty
	var corb_n: int = clampi(int(round(w / 0.95)), 3, 6)
	for ci in range(corb_n):
		var cx: float = -w * 0.42 + (w * 0.84) * (float(ci) / maxf(1.0, float(corb_n - 1)))
		var corb := _micro_tex_box(b, Vector3(0.12, 0.26, 0.26), Vector3(cx, jet_y - jet_h * 0.5 - 0.14, fz + 0.10), TEX_TIMBER, 0.86)
		corb.rotation_degrees.x = 24.0

	# Crooked medieval brick chimney leaning gently off the rear roofline
	var chim := HD2DLib.make_textured_box(Vector3(0.46, roof_h + 0.85, 0.46), TEX_BRICK, 0.80, 0.90, Color(0.86, 0.78, 0.74))
	chim.position = Vector3(-w * 0.28, wall_h + roof_h * 0.68, -d * 0.20)
	chim.rotation_degrees.z = 5.5
	b.add_child(chim)
	var pot := _micro_box(b, Vector3(0.24, 0.26, 0.24), Vector3(-w * 0.28 - 0.08, wall_h + roof_h * 1.16, -d * 0.20), Color(0.62, 0.34, 0.24), 0.86)
	pot.rotation_degrees.z = 5.5

	# Dyer alley drying pole + draped woven indigo broadcloth
	if is_dyer:
		var pole := _micro_tex_box(b, Vector3(0.08, 0.08, 0.96), Vector3(w * 0.26, wall_h * 0.82, fz + 0.52), TEX_OAK, 0.85)
		pole.rotation_degrees.x = -8.0
		_micro_tex_box(b, Vector3(0.05, 0.72, 0.58), Vector3(w * 0.26, wall_h * 0.82 - 0.38, fz + 0.62), TEX_CANVAS, 1.35, Color(0.24, 0.38, 0.66))


static func _accent_market_arcade(b: Node3D, w: float, wall_h: float, d: float) -> void:
	var fz: float = d * 0.5
	var col_h: float = minf(1.48, wall_h * 0.54)
	var pier_n: int = clampi(int(round(w / 1.15)), 3, 6)
	# Recessed dark arcade shadow band + dressed limestone colonnade piers & spandrel beam
	var recess := HD2DLib.make_color_box(Vector3(w * 0.90, col_h - 0.08, 0.10), Color(0.14, 0.12, 0.11), 0.94)
	recess.position = Vector3(0.0, col_h * 0.5, fz + 0.02)
	b.add_child(recess)
	for pi in range(pier_n):
		var px: float = -w * 0.44 + (w * 0.88) * (float(pi) / maxf(1.0, float(pier_n - 1)))
		var pier := HD2DLib.make_textured_box(Vector3(0.22, col_h, 0.26), TEX_LIMESTONE, 0.82, 0.90, Color(0.96, 0.93, 0.86))
		pier.position = Vector3(px, col_h * 0.5, fz + 0.14)
		b.add_child(pier)
		var cap := _micro_tex_box(b, Vector3(0.28, 0.10, 0.30), Vector3(px, col_h - 0.04, fz + 0.14), TEX_LIMESTONE, 0.86)
		cap.visibility_range_end = MICRO_LOD_DIST
	var lintel := HD2DLib.make_textured_box(Vector3(w * 0.94, 0.22, 0.28), TEX_LIMESTONE, 0.80, 0.88, Color(0.98, 0.95, 0.88))
	lintel.position = Vector3(0.0, col_h + 0.09, fz + 0.14)
	b.add_child(lintel)


static func _accent_cozy_cottage(b: Node3D, w: float, wall_h: float, roof_h: float, d: float, is_beguinage: bool) -> void:
	var fz: float = d * 0.5
	# Decorative timber vergeboards on eaves + side herb planter box
	var eave := _micro_tex_box(b, Vector3(w + 0.24, 0.10, 0.14), Vector3(0.0, wall_h + 0.04, fz + 0.14), TEX_TIMBER, 0.85)
	eave.visibility_range_end = MICRO_LOD_DIST
	if is_beguinage:
		# Whitewashed cloister garden bench & tiny wall niche cross
		_micro_tex_box(b, Vector3(0.92, 0.28, 0.28), Vector3(-w * 0.26, 0.14, fz + 0.22), TEX_OAK, 0.86)
		_micro_box(b, Vector3(0.06, 0.28, 0.05), Vector3(0.0, wall_h + roof_h * 0.45, fz + 0.08), Color(0.88, 0.74, 0.32), 0.42, Color.BLACK, 0.0, 0.65)
		_micro_box(b, Vector3(0.18, 0.06, 0.05), Vector3(0.0, wall_h + roof_h * 0.49, fz + 0.08), Color(0.88, 0.74, 0.32), 0.42, Color.BLACK, 0.0, 0.65)


static func _accent_manor_or_cloister(b: Node3D, w: float, wall_h: float, roof_h: float, d: float, is_cloister: bool) -> void:
	var fz: float = d * 0.5
	# Carved Gobertange sandstone cornice stringcourse + twin crest finials
	var cornice := HD2DLib.make_textured_box(Vector3(w + 0.18, 0.14, d + 0.18), TEX_LIMESTONE, 0.82, 0.88, Color(1.02, 0.98, 0.88))
	cornice.position = Vector3(0.0, wall_h - 0.04, 0.0)
	b.add_child(cornice)
	for gx: float in [-w * 0.25, w * 0.25]:
		var spire_f := HD2DLib.make_textured_cylinder(0.03, 0.11, 0.58, TEX_LIMESTONE, 0.84, 0.88)
		spire_f.position = Vector3(gx, wall_h + roof_h + 0.28, fz * 0.62)
		spire_f.visibility_range_end = 56.0
		b.add_child(spire_f)
	if is_cloister:
		# Pointed Gothic lancet mullion surround above portal
		_add_window(b, Vector3(0.0, wall_h * 0.76, fz + 0.04), Vector2(0.54, 0.78), Color(0.98, 0.80, 0.42), 0.95)


static func _accent_foundry_shed(b: Node3D, w: float, wall_h: float, roof_h: float, d: float) -> void:
	# Tall industrial soot-brick chimney stack w/ iron tie bands + glowing vent slit
	var stack := HD2DLib.make_textured_box(Vector3(0.68, roof_h + 2.35, 0.68), TEX_BRICK, 0.76, 0.92, Color(0.66, 0.60, 0.58))
	stack.position = Vector3(w * 0.28, wall_h + (roof_h + 2.35) * 0.46, -d * 0.16)
	b.add_child(stack)
	for by: float in [wall_h + 1.0, wall_h + 2.0]:
		var band := _micro_box(b, Vector3(0.74, 0.08, 0.74), Vector3(w * 0.28, by, -d * 0.16), Color(0.18, 0.19, 0.22), 0.50, Color.BLACK, 0.0, 0.72)
		band.visibility_range_end = 58.0
	_micro_box(b, Vector3(0.72, 0.32, 0.06), Vector3(-w * 0.22, 0.62, d * 0.5 + 0.05), Color(0.98, 0.44, 0.10), 0.30, Color(1.0, 0.48, 0.12), 1.8)


static func _accent_warehouse_hoist(b: Node3D, w: float, wall_h: float, roof_h: float, d: float) -> void:
	var fz: float = d * 0.5
	# Heavy timber loading bay canopy + attic crane hoist
	var hood := HD2DLib.make_textured_box(Vector3(minf(1.45, w * 0.42), 0.14, 0.72), TEX_SLATE_ROOF, 0.78, 0.86)
	hood.position = Vector3(0.0, wall_h + roof_h * 0.78, fz + 0.32)
	hood.rotation_degrees.x = 12.0
	b.add_child(hood)
	_add_attic_hoist_beam(b, wall_h + roof_h * 0.66, fz)


static func _accent_garrison_stone(b: Node3D, w: float, wall_h: float, d: float) -> void:
	var fz: float = d * 0.5
	# Crenellated stone parapet merlons along the front wallhead
	var m_cnt: int = clampi(int(round(w / 0.85)), 3, 7)
	for mi in range(m_cnt):
		var mx: float = -w * 0.44 + (w * 0.88) * (float(mi) / maxf(1.0, float(m_cnt - 1)))
		var merl := HD2DLib.make_textured_box(Vector3(0.36, 0.34, 0.22), TEX_STONE, 0.82, 0.90, Color(0.84, 0.86, 0.90))
		merl.position = Vector3(mx, wall_h + 0.18, fz + 0.02)
		b.add_child(merl)


static func _add_attic_hoist_beam(b: Node3D, y_pos: float, fz: float) -> void:
	var beam := HD2DLib.make_textured_box(Vector3(0.16, 0.16, 1.05), TEX_OAK, 0.84, 0.86)
	beam.position = Vector3(0.0, y_pos, fz + 0.42)
	b.add_child(beam)
	var brace := _micro_tex_box(b, Vector3(0.12, 0.12, 0.56), Vector3(0.0, y_pos - 0.22, fz + 0.24), TEX_TIMBER, 0.84)
	brace.rotation_degrees.x = 42.0
	_micro_box(b, Vector3(0.04, 0.92, 0.04), Vector3(0.0, y_pos - 0.48, fz + 0.84), Color(0.78, 0.66, 0.42), 0.90)
	_micro_box(b, Vector3(0.12, 0.12, 0.12), Vector3(0.0, y_pos - 0.96, fz + 0.84), Color(0.20, 0.22, 0.26), 0.48, Color.BLACK, 0.0, 0.72)


static func _add_cantilevered_balcony(b: Node3D, w: float, wall_h: float, d: float) -> void:
	var fz: float = d * 0.5
	var bw: float = minf(1.85, w * 0.46)
	var by: float = wall_h * 0.56
	var deck := HD2DLib.make_textured_box(Vector3(bw, 0.10, 0.54), TEX_OAK, 0.84, 0.86)
	deck.position = Vector3(0.0, by, fz + 0.27)
	b.add_child(deck)
	var rail := _micro_tex_box(b, Vector3(bw + 0.04, 0.08, 0.08), Vector3(0.0, by + 0.46, fz + 0.50), TEX_TIMBER, 0.85)
	rail.visibility_range_end = MICRO_LOD_DIST
	for sx: float in [-bw * 0.46, 0.0, bw * 0.46]:
		_micro_tex_box(b, Vector3(0.08, 0.44, 0.08), Vector3(sx, by + 0.24, fz + 0.50), TEX_TIMBER, 0.85)
		var corb := _micro_tex_box(b, Vector3(0.10, 0.26, 0.34), Vector3(sx, by - 0.16, fz + 0.20), TEX_TIMBER, 0.85)
		corb.rotation_degrees.x = 28.0


static func _add_corner_ivy_clusters(b: Node3D, w: float, wall_h: float, d: float) -> void:
	var fz: float = d * 0.5
	var ivy_c := Color(0.18, 0.44, 0.22)
	var ivy_hi := Color(0.26, 0.54, 0.28)
	for ii in range(3):
		var iy: float = 0.48 + float(ii) * (wall_h * 0.26)
		_micro_box(b, Vector3(0.32, 0.42, 0.08), Vector3(-w * 0.42 + float(ii % 2) * 0.08, iy, fz + 0.04), ivy_c if ii % 2 == 0 else ivy_hi, 0.90)


# ==============================================================================
# 2. TEN TRULY BESPOKE MULTI-PART 3D LANDMARKS
# ==============================================================================

static func _build_landmark_gravensteen(root: Node3D, center3: Vector3, w: float, d: float, yaw: float) -> Node3D:
	var keep := Node3D.new()
	keep.name = "LandmarkGravensteen"
	keep.position = center3
	keep.rotation.y = yaw
	root.add_child(keep)

	var st_tint := Color(0.84, 0.87, 0.92)
	var dk_tint := Color(0.76, 0.80, 0.86)

	# 1. Outer crenellated curtain hall + stone plinth
	var plinth := HD2DLib.make_textured_box(Vector3(w + 0.24, 0.45, d + 0.24), TEX_STONE, 0.70, 0.92, dk_tint)
	plinth.position = Vector3(0.0, 0.225, 0.0)
	keep.add_child(plinth)

	var hall := HD2DLib.make_textured_box(Vector3(w, 3.65, d), TEX_STONE, 0.64, 0.90, st_tint)
	hall.position = Vector3(0.0, 2.25, 0.0)
	keep.add_child(hall)

	# Crenellated merlons around all 4 parapet sides
	for mx_i in range(7):
		var mx: float = -w * 0.44 + w * 0.88 * (float(mx_i) / 6.0)
		for mz_s: float in [-d * 0.48, d * 0.48]:
			var mb := HD2DLib.make_textured_box(Vector3(0.56, 0.48, 0.34), TEX_STONE, 0.80, 0.90, dk_tint)
			mb.position = Vector3(mx, 4.30, mz_s)
			keep.add_child(mb)
	for mz_i in range(5):
		var mz: float = -d * 0.40 + d * 0.80 * (float(mz_i) / 4.0)
		for mx_s: float in [-w * 0.48, w * 0.48]:
			var mb2 := HD2DLib.make_textured_box(Vector3(0.34, 0.48, 0.56), TEX_STONE, 0.80, 0.90, dk_tint)
			mb2.position = Vector3(mx_s, 4.30, mz)
			keep.add_child(mb2)

	# 2. Four circular machicolated corner turrets with stone corbel collars & conical slate roofs
	for cx: float in [-w * 0.48, w * 0.48]:
		for cz: float in [-d * 0.48, d * 0.48]:
			var shaft := HD2DLib.make_textured_cylinder(0.62, 0.68, 5.2, TEX_STONE, 0.72, 0.88, st_tint)
			shaft.position = Vector3(cx, 2.6, cz)
			keep.add_child(shaft)
			var mach := HD2DLib.make_textured_cylinder(0.76, 0.66, 0.46, TEX_STONE, 0.76, 0.88, dk_tint)
			mach.position = Vector3(cx, 5.15, cz)
			keep.add_child(mach)
			var cone := HD2DLib.make_textured_cylinder(0.06, 0.86, 1.85, TEX_SLATE_ROOF, 0.78, 0.84)
			cone.position = Vector3(cx, 6.30, cz)
			keep.add_child(cone)

	# 3. Projecting Barbican Gatehouse on front (+Z) with recessed arch & iron portcullis
	var barb_w: float = minf(2.65, w * 0.32)
	var barb := HD2DLib.make_textured_box(Vector3(barb_w, 3.85, 1.15), TEX_STONE, 0.68, 0.90, dk_tint)
	barb.position = Vector3(0.0, 1.925, d * 0.5 + 0.46)
	keep.add_child(barb)
	var arch_void := HD2DLib.make_color_box(Vector3(1.42, 2.10, 0.24), Color(0.08, 0.08, 0.10), 0.94)
	arch_void.position = Vector3(0.0, 1.05, d * 0.5 + 0.96)
	keep.add_child(arch_void)
	for pbi in range(5):
		var pbx: float = -0.52 + float(pbi) * 0.26
		var bar := HD2DLib.make_color_box(Vector3(0.06, 1.45, 0.06), Color(0.18, 0.20, 0.24), 0.46, Color.BLACK, 0.0, 0.72)
		bar.position = Vector3(pbx, 1.42, d * 0.5 + 1.04)
		keep.add_child(bar)
	for pby: float in [1.15, 1.65]:
		var hbar := HD2DLib.make_color_box(Vector3(1.26, 0.06, 0.06), Color(0.18, 0.20, 0.24), 0.46, Color.BLACK, 0.0, 0.72)
		hbar.position = Vector3(0.0, pby, d * 0.5 + 1.04)
		keep.add_child(hbar)

	# 4. Pitched-roof central stone Donjon rising majestically above the curtain walls
	var dw: float = w * 0.46
	var dd: float = d * 0.48
	var donjon := HD2DLib.make_textured_box(Vector3(dw, 3.6, dd), TEX_STONE, 0.66, 0.88, dk_tint)
	donjon.position = Vector3(0.0, 5.75, -0.35)
	keep.add_child(donjon)
	for ti in range(4):
		var frac: float = float(ti) / 4.0
		var slab := HD2DLib.make_textured_box(Vector3(dw + 0.14, 0.34, dd * (1.0 - frac * 0.80)), TEX_SLATE_ROOF, 0.72, 0.84)
		slab.position = Vector3(0.0, 7.72 + float(ti) * 0.34, -0.35)
		keep.add_child(slab)

	# 5. Exterior stone stair rampart climbing the east flank
	for si in range(6):
		var frac: float = float(si) / 5.0
		var st := HD2DLib.make_textured_box(Vector3(0.62, 0.45 + frac * 2.1, 0.48), TEX_STONE, 0.78, 0.90, st_tint)
		st.position = Vector3(w * 0.5 + 0.32, (0.45 + frac * 2.1) * 0.5, d * 0.28 - frac * (d * 0.54))
		keep.add_child(st)

	# Warm torchlit arrow-slit windows
	for wx: float in [-w * 0.30, w * 0.30]:
		_add_window(keep, Vector3(wx, 2.65, d * 0.5 + 0.02), Vector2(0.40, 0.86), Color(1.0, 0.66, 0.24), 1.45)
	_add_window(keep, Vector3(0.0, 6.15, -0.35 + dd * 0.5 + 0.02), Vector2(0.56, 0.96), Color(1.0, 0.72, 0.30), 1.65)
	return keep


static func _build_landmark_belfry(root: Node3D, center3: Vector3, w: float, d: float, yaw: float, handles: Dictionary) -> Node3D:
	var belf := Node3D.new()
	belf.name = "LandmarkGhentBelfry"
	belf.position = center3
	belf.rotation.y = yaw
	root.add_child(belf)

	# 1. Cloth Hall gothic stone base + corner buttresses
	var base := HD2DLib.make_textured_box(Vector3(w, 3.4, d), TEX_TRACERY, 0.66, 0.88)
	base.position = Vector3(0.0, 1.7, 0.0)
	belf.add_child(base)
	for bx: float in [-w * 0.48, w * 0.48]:
		for bz: float in [-d * 0.48, d * 0.48]:
			var but := HD2DLib.make_textured_box(Vector3(0.52, 3.7, 0.52), TEX_STONE, 0.76, 0.90)
			but.position = Vector3(bx, 1.85, bz)
			belf.add_child(but)
	# Portal arch
	var door := HD2DLib.make_textured_box(Vector3(1.24, 1.85, 0.14), TEX_OAK, 0.85, 0.86)
	door.position = Vector3(0.0, 0.925, d * 0.5 + 0.06)
	belf.add_child(door)

	# 2. Multi-tiered Gothic tracery shaft (2 stepped stages)
	var stage1 := HD2DLib.make_textured_box(Vector3(3.10, 4.4, 3.10), TEX_TRACERY, 0.64, 0.88)
	stage1.position = Vector3(0.0, 5.5, -0.18)
	belf.add_child(stage1)
	var cornice1 := HD2DLib.make_textured_box(Vector3(3.38, 0.24, 3.38), TEX_STONE, 0.80, 0.88)
	cornice1.position = Vector3(0.0, 7.72, -0.18)
	belf.add_child(cornice1)

	# 4-sided Clock Dials (gilded frames + dark face + gold hands) on stage 1
	var clock_specs: Array = [
		[Vector3(0.0, 6.45, 1.39), 0.0],
		[Vector3(0.0, 6.45, -1.75), PI],
		[Vector3(1.57, 6.45, -0.18), PI * 0.5],
		[Vector3(-1.57, 6.45, -0.18), -PI * 0.5],
	]
	for cs in clock_specs:
		var cnode := Node3D.new()
		cnode.position = Vector3(cs[0])
		cnode.rotation.y = float(cs[1])
		belf.add_child(cnode)
		var rim := HD2DLib.make_color_box(Vector3(1.16, 1.16, 0.08), Color(0.92, 0.76, 0.28), 0.34, Color(0.96, 0.80, 0.30), 0.45, 0.82)
		cnode.add_child(rim)
		var face := HD2DLib.make_color_box(Vector3(0.94, 0.94, 0.10), Color(0.10, 0.12, 0.18), 0.55)
		cnode.add_child(face)
		var h_hand := HD2DLib.make_color_box(Vector3(0.07, 0.36, 0.12), Color(1.0, 0.86, 0.36), 0.28, Color(1.0, 0.84, 0.32), 0.85, 0.85)
		h_hand.position = Vector3(0.0, 0.12, 0.02)
		cnode.add_child(h_hand)
		var m_hand := HD2DLib.make_color_box(Vector3(0.32, 0.06, 0.12), Color(1.0, 0.86, 0.36), 0.28, Color(1.0, 0.84, 0.32), 0.85, 0.85)
		m_hand.position = Vector3(0.12, 0.0, 0.02)
		cnode.add_child(m_hand)

	# 3. Open 4-Arch Bell Chamber with visible hanging 3D Bronze Bell (`belfry_bell_pivot`)!
	var ch_y: float = 9.25
	var ch_h: float = 2.65
	for px: float in [-1.18, 1.18]:
		for pz: float in [-1.18, 1.18]:
			var pier := HD2DLib.make_textured_box(Vector3(0.56, ch_h, 0.56), TEX_TRACERY, 0.74, 0.88)
			pier.position = Vector3(px, ch_y, -0.18 + pz)
			belf.add_child(pier)
			# 4 Corner Pinnacle Turrets crowning the bell chamber
			var pin := HD2DLib.make_textured_cylinder(0.05, 0.28, 2.25, TEX_STONE, 0.78, 0.88)
			pin.position = Vector3(px, ch_y + ch_h * 0.5 + 1.18, -0.18 + pz)
			belf.add_child(pin)

	var bell_lintel := HD2DLib.make_textured_box(Vector3(2.96, 0.42, 2.96), TEX_TRACERY, 0.74, 0.88)
	bell_lintel.position = Vector3(0.0, ch_y + ch_h * 0.5 + 0.18, -0.18)
	belf.add_child(bell_lintel)

	# Great Bell Roland — 3D Bronze Bell suspended inside the open chamber!
	var bell_piv := Node3D.new()
	bell_piv.name = "BelfryBellPivot"
	bell_piv.position = Vector3(0.0, ch_y + 0.96, -0.18)
	belf.add_child(bell_piv)
	var yoke := HD2DLib.make_textured_box(Vector3(1.10, 0.22, 0.26), TEX_TIMBER, 0.82, 0.86)
	bell_piv.add_child(yoke)
	var bell_crown := HD2DLib.make_textured_cylinder(0.26, 0.48, 0.62, TEX_GOLD, 0.72, 0.38, Color(0.82, 0.64, 0.26))
	bell_crown.position = Vector3(0.0, -0.44, 0.0)
	bell_piv.add_child(bell_crown)
	var bell_lip := HD2DLib.make_textured_cylinder(0.48, 0.68, 0.48, TEX_GOLD, 0.72, 0.34, Color(0.88, 0.70, 0.28))
	bell_lip.position = Vector3(0.0, -0.96, 0.0)
	bell_piv.add_child(bell_lip)
	var clapper := HD2DLib.make_color_box(Vector3(0.14, 0.38, 0.14), Color(0.22, 0.20, 0.18), 0.44, Color.BLACK, 0.0, 0.78)
	clapper.position = Vector3(0.0, -1.24, 0.0)
	bell_piv.add_child(clapper)
	handles["belfry_bell_pivot"] = bell_piv

	# 4. Octagonal Slate Spire
	var lantern_drum := HD2DLib.make_textured_cylinder(1.12, 1.24, 1.35, TEX_TRACERY, 0.72, 0.88)
	lantern_drum.position = Vector3(0.0, 11.45, -0.18)
	belf.add_child(lantern_drum)
	var spire := HD2DLib.make_textured_cylinder(0.10, 1.28, 3.25, TEX_SLATE_ROOF, 0.74, 0.84)
	spire.position = Vector3(0.0, 13.75, -0.18)
	belf.add_child(spire)

	# 5. Sculpted 3D Gilded Dragon Weathervane atop the Belfry!
	var vane := Node3D.new()
	vane.name = "GildedDragonWeathervane"
	vane.position = Vector3(0.0, 15.65, -0.18)
	belf.add_child(vane)
	var gold_c := Color(1.0, 0.84, 0.28)
	var gold_e := Color(1.0, 0.86, 0.32)
	var post := HD2DLib.make_color_box(Vector3(0.10, 0.95, 0.10), gold_c, 0.28, gold_e, 1.2, 0.88)
	vane.add_child(post)
	var d_body := HD2DLib.make_color_box(Vector3(0.76, 0.26, 0.22), gold_c, 0.24, gold_e, 1.6, 0.92)
	d_body.position = Vector3(0.08, 0.56, 0.0)
	vane.add_child(d_body)
	var d_neck := HD2DLib.make_color_box(Vector3(0.24, 0.42, 0.16), gold_c, 0.24, gold_e, 1.6, 0.92)
	d_neck.position = Vector3(0.46, 0.78, 0.0)
	d_neck.rotation_degrees.z = -26.0
	vane.add_child(d_neck)
	var d_head := HD2DLib.make_color_box(Vector3(0.32, 0.16, 0.14), gold_c, 0.24, gold_e, 1.8, 0.92)
	d_head.position = Vector3(0.64, 0.94, 0.0)
	vane.add_child(d_head)
	var d_tail := HD2DLib.make_color_box(Vector3(0.72, 0.10, 0.10), gold_c, 0.24, gold_e, 1.5, 0.92)
	d_tail.position = Vector3(-0.56, 0.52, 0.0)
	d_tail.rotation_degrees.z = 16.0
	vane.add_child(d_tail)
	for ws: float in [-1.0, 1.0]:
		var wing := HD2DLib.make_color_box(Vector3(0.46, 0.42, 0.06), gold_c, 0.24, gold_e, 1.6, 0.92)
		wing.position = Vector3(0.02, 0.84, ws * 0.26)
		wing.rotation_degrees = Vector3(ws * -28.0, 0.0, 18.0)
		vane.add_child(wing)

	_add_window(belf, Vector3(-w * 0.28, 2.2, d * 0.5 + 0.02), Vector2(0.56, 0.96), Color(1.0, 0.78, 0.36), 1.2)
	_add_window(belf, Vector3(w * 0.28, 2.2, d * 0.5 + 0.02), Vector2(0.56, 0.96), Color(1.0, 0.78, 0.36), 1.2)
	return belf


static func _build_landmark_st_bavo(root: Node3D, center3: Vector3, w: float, d: float, yaw: float) -> Node3D:
	var cath := Node3D.new()
	cath.name = "LandmarkStBavoCathedral"
	cath.position = center3
	cath.rotation.y = yaw
	root.add_child(cath)

	# 1. Cruciform Gothic Nave + Projecting Transepts
	var nave_w: float = w * 0.62
	var nave_h: float = 4.2
	var nave := HD2DLib.make_textured_box(Vector3(nave_w, nave_h, d * 0.96), TEX_TRACERY, 0.64, 0.88)
	nave.position = Vector3(0.0, nave_h * 0.5, 0.0)
	cath.add_child(nave)

	# Steep Gothic nave roof
	for ti in range(4):
		var frac: float = float(ti) / 4.0
		var rslab := HD2DLib.make_textured_box(Vector3(nave_w * (1.0 - frac * 0.82), 0.48, d * 0.98), TEX_SLATE_ROOF, 0.70, 0.84)
		rslab.position = Vector3(0.0, nave_h + 0.24 + float(ti) * 0.48, 0.0)
		cath.add_child(rslab)

	# Projecting cross-transepts
	var trans_d: float = d * 0.36
	var trans := HD2DLib.make_textured_box(Vector3(w * 0.96, 3.65, trans_d), TEX_TRACERY, 0.66, 0.88)
	trans.position = Vector3(0.0, 1.825, -d * 0.06)
	cath.add_child(trans)
	for ti in range(3):
		var frac: float = float(ti) / 3.0
		var tslab := HD2DLib.make_textured_box(Vector3(w * 0.98, 0.44, trans_d * (1.0 - frac * 0.78)), TEX_SLATE_ROOF, 0.70, 0.84)
		tslab.position = Vector3(0.0, 3.85 + float(ti) * 0.44, -d * 0.06)
		cath.add_child(tslab)

	# 2. Stepped Flying Buttresses along nave flanks
	for bz: float in [-d * 0.36, -d * 0.14, d * 0.16, d * 0.36]:
		for sx: float in [-1.0, 1.0]:
			var pier := HD2DLib.make_textured_box(Vector3(0.38, 3.45, 0.42), TEX_STONE, 0.78, 0.90)
			pier.position = Vector3(sx * (nave_w * 0.5 + 0.62), 1.725, bz)
			cath.add_child(pier)
			var pin := HD2DLib.make_textured_cylinder(0.04, 0.22, 0.95, TEX_STONE, 0.80, 0.88)
			pin.position = Vector3(sx * (nave_w * 0.5 + 0.62), 3.92, bz)
			cath.add_child(pin)
			var flyer := HD2DLib.make_textured_box(Vector3(0.76, 0.26, 0.24), TEX_STONE, 0.80, 0.88)
			flyer.position = Vector3(sx * (nave_w * 0.5 + 0.30), 3.15, bz)
			flyer.rotation_degrees.z = -sx * 24.0
			cath.add_child(flyer)

	# 3. Tall West Bell Tower rising above front portal
	var twr := HD2DLib.make_textured_box(Vector3(2.85, 6.8, 2.75), TEX_TRACERY, 0.66, 0.88)
	twr.position = Vector3(0.0, 6.2, d * 0.26)
	cath.add_child(twr)
	for px: float in [-1.25, 1.25]:
		for pz: float in [-1.20, 1.20]:
			var tpin := HD2DLib.make_textured_cylinder(0.05, 0.22, 1.65, TEX_STONE, 0.78, 0.88)
			tpin.position = Vector3(px, 10.35, d * 0.26 + pz)
			cath.add_child(tpin)
	var spire := HD2DLib.make_textured_cylinder(0.08, 1.26, 3.8, TEX_SLATE_ROOF, 0.74, 0.84)
	spire.position = Vector3(0.0, 11.45, d * 0.26)
	cath.add_child(spire)

	# 4. Recessed Rose Window + Stained-Glass Lancets + Warm Volumetric God-Ray Beams
	var fz: float = d * 0.48
	var rose_rim := HD2DLib.make_textured_cylinder(0.92, 0.92, 0.14, TEX_STONE, 0.82, 0.88)
	rose_rim.rotation.x = PI * 0.5
	rose_rim.position = Vector3(0.0, 3.35, fz + 0.04)
	cath.add_child(rose_rim)
	var rose_glow := HD2DLib.make_color_box(Vector3(1.24, 1.24, 0.08), Color(0.96, 0.44, 0.20), 0.24, Color(1.0, 0.54, 0.22), 2.1, 0.05)
	rose_glow.rotation_degrees.z = 45.0
	rose_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rose_glow.position = Vector3(0.0, 3.35, fz + 0.10)
	cath.add_child(rose_glow)

	_add_window(cath, Vector3(-nave_w * 0.34, 2.25, fz + 0.04), Vector2(0.58, 1.48), Color(0.36, 0.64, 1.0), 1.65)
	_add_window(cath, Vector3(nave_w * 0.34, 2.25, fz + 0.04), Vector2(0.58, 1.48), Color(0.96, 0.34, 0.30), 1.65)
	_add_window(cath, Vector3(0.0, 7.6, d * 0.26 + 1.38), Vector2(0.86, 1.55), Color(1.0, 0.78, 0.38), 1.4)

	for rx_off: float in [-1.5, 0.0, 1.5]:
		cath.add_child(HD2DLib.make_god_ray_beam(Vector3(rx_off, 2.5, fz + 1.9), 3.9, 0.85, Color(1.0, 0.86, 0.56, 0.09)))
	return cath


static func _build_landmark_vleeshuis(root: Node3D, center3: Vector3, w: float, d: float, yaw: float) -> Node3D:
	var hall := Node3D.new()
	hall.name = "LandmarkGrootVleeshuis"
	hall.position = center3
	hall.rotation.y = yaw
	root.add_child(hall)

	# 1. Long stone hall + open ground-floor timber butcher arcade
	var wall_h: float = 2.85
	var core := HD2DLib.make_textured_box(Vector3(w, wall_h, d * 0.78), TEX_STONE, 0.66, 0.90, Color(0.96, 0.92, 0.84))
	core.position = Vector3(0.0, wall_h * 0.5, -d * 0.10)
	hall.add_child(core)

	# Open timber butcher arcade along front (+Z)
	var arc_z: float = d * 0.44
	var post_n: int = 6
	for pi in range(post_n):
		var px: float = -w * 0.45 + (w * 0.90) * (float(pi) / float(post_n - 1))
		var post := HD2DLib.make_textured_box(Vector3(0.18, 1.85, 0.18), TEX_TIMBER, 0.82, 0.88)
		post.position = Vector3(px, 0.925, arc_z)
		hall.add_child(post)
	var arc_roof := HD2DLib.make_textured_box(Vector3(w + 0.16, 0.18, d * 0.34), TEX_SLATE_ROOF, 0.74, 0.84)
	arc_roof.position = Vector3(0.0, 1.92, arc_z - 0.16)
	arc_roof.rotation_degrees.x = 16.0
	hall.add_child(arc_roof)
	# Butcher counter & crimson awning trim inside arcade
	var block := HD2DLib.make_textured_box(Vector3(w * 0.66, 0.56, 0.48), TEX_OAK, 0.82, 0.86)
	block.position = Vector3(0.0, 0.28, arc_z - 0.26)
	hall.add_child(block)

	# 2. Steep dormered slate roof (5 tiers + 3 prominent dormer lucarnes)
	var roof_h: float = 2.25
	for ti in range(5):
		var frac: float = float(ti) / 5.0
		var slab := HD2DLib.make_textured_box(Vector3(w + 0.22, roof_h / 5.0 + 0.02, (d + 0.26) * (1.0 - frac * 0.84)), TEX_SLATE_ROOF, 0.68, 0.84)
		slab.position = Vector3(0.0, wall_h + (float(ti) + 0.5) * (roof_h / 5.0), -0.06)
		hall.add_child(slab)
	for di in range(3):
		var dx: float = -w * 0.30 + w * 0.30 * float(di)
		var dorm := HD2DLib.make_textured_box(Vector3(0.68, 0.64, 0.66), TEX_STONE, 0.78, 0.88)
		dorm.position = Vector3(dx, wall_h + 0.62, d * 0.22)
		hall.add_child(dorm)
		var dcap := HD2DLib.make_textured_box(Vector3(0.78, 0.28, 0.74), TEX_SLATE_ROOF, 0.80, 0.84)
		dcap.position = Vector3(dx, wall_h + 1.06, d * 0.22)
		hall.add_child(dcap)
		_add_window(hall, Vector3(dx, wall_h + 0.62, d * 0.22 + 0.34), Vector2(0.32, 0.38), Color(1.0, 0.76, 0.36), 1.1)

	# 3. Cylindrical Corner Stair Turret at NW/SE corner
	var tur := HD2DLib.make_textured_cylinder(0.58, 0.64, 4.65, TEX_STONE, 0.74, 0.88, Color(0.94, 0.90, 0.84))
	tur.position = Vector3(w * 0.48, 2.325, d * 0.38)
	hall.add_child(tur)
	var tcone := HD2DLib.make_textured_cylinder(0.06, 0.74, 1.55, TEX_SLATE_ROOF, 0.76, 0.84)
	tcone.position = Vector3(w * 0.48, 5.42, d * 0.38)
	hall.add_child(tcone)
	return hall


static func _build_landmark_tavern(root: Node3D, center3: Vector3, w: float, d: float, yaw: float) -> Node3D:
	var inn := Node3D.new()
	inn.name = "LandmarkCrookedLoomTavern"
	inn.position = center3
	inn.rotation.y = yaw
	root.add_child(inn)

	# 1. L-shaped half-timbered main inn + east cross-wing
	var main_w: float = w * 0.68
	var wing_w: float = w * 0.40
	var low_h: float = 1.45
	var up_h: float = 1.40

	var m_low := HD2DLib.make_textured_box(Vector3(main_w, low_h, d * 0.82), TEX_BRICK, 0.68, 0.88)
	m_low.position = Vector3(-w * 0.16, low_h * 0.5, -d * 0.06)
	inn.add_child(m_low)
	var m_up := HD2DLib.make_textured_box(Vector3(main_w + 0.16, up_h, d * 0.88), TEX_PLASTER, 0.64, 0.86, Color(0.98, 0.92, 0.78))
	m_up.position = Vector3(-w * 0.16, low_h + up_h * 0.5, -d * 0.04)
	inn.add_child(m_up)

	# East projecting cross-wing forming L-shape
	var e_low := HD2DLib.make_textured_box(Vector3(wing_w, low_h, d * 0.98), TEX_BRICK, 0.68, 0.88)
	e_low.position = Vector3(w * 0.30, low_h * 0.5, 0.02)
	inn.add_child(e_low)
	var e_up := HD2DLib.make_textured_box(Vector3(wing_w + 0.12, up_h + 0.25, d * 1.04), TEX_PLASTER, 0.64, 0.86, Color(0.98, 0.92, 0.78))
	e_up.position = Vector3(w * 0.30, low_h + (up_h + 0.25) * 0.5, 0.04)
	inn.add_child(e_up)

	# Pitched clay roofs on both wings
	for ti in range(4):
		var frac: float = float(ti) / 4.0
		var r1 := HD2DLib.make_textured_box(Vector3(main_w + 0.24, 0.38, (d * 0.92) * (1.0 - frac * 0.82)), TEX_CLAY_ROOF, 0.70, 0.84)
		r1.position = Vector3(-w * 0.16, low_h + up_h + 0.19 + float(ti) * 0.38, -d * 0.04)
		inn.add_child(r1)
		var r2 := HD2DLib.make_textured_box(Vector3((wing_w + 0.20) * (1.0 - frac * 0.82), 0.42, d * 1.12), TEX_CLAY_ROOF, 0.70, 0.84)
		r2.position = Vector3(w * 0.30, low_h + up_h + 0.25 + 0.21 + float(ti) * 0.42, 0.04)
		inn.add_child(r2)

	# 2. Cantilevered timber balcony + balustrade over front court
	_add_cantilevered_balcony(inn, main_w, low_h + up_h, d * 0.82)

	# 3. Tall brick hearth chimney
	var chim := HD2DLib.make_textured_box(Vector3(0.62, 4.95, 0.62), TEX_BRICK, 0.78, 0.90)
	chim.position = Vector3(-w * 0.44, 2.48, -d * 0.20)
	inn.add_child(chim)
	var cap := HD2DLib.make_textured_box(Vector3(0.74, 0.14, 0.74), TEX_STONE, 0.84, 0.90)
	cap.position = Vector3(-w * 0.44, 5.02, -d * 0.20)
	inn.add_child(cap)

	# 4. Swinging wrought-iron loom sign + glowing porch lantern + keg terrace
	var fz: float = d * 0.52
	var arm := _micro_box(inn, Vector3(0.06, 0.06, 0.76), Vector3(w * 0.30, 2.25, fz + 0.36), Color(0.16, 0.17, 0.20), 0.48, Color.BLACK, 0.0, 0.75)
	arm.visibility_range_end = 56.0
	var sign_b := _micro_tex_box(inn, Vector3(0.08, 0.46, 0.54), Vector3(w * 0.30, 1.94, fz + 0.54), TEX_OAK, 0.85, Color(0.92, 0.76, 0.34))
	sign_b.visibility_range_end = 56.0
	var porch_l := HD2DLib.make_color_box(Vector3(0.18, 0.24, 0.18), Color(1.0, 0.82, 0.36), 0.25, Color(1.0, 0.76, 0.30), 2.0)
	porch_l.position = Vector3(-0.62, 1.68, fz - 0.02)
	inn.add_child(porch_l)

	# Keg terrace barrels
	for kx: float in [-w * 0.38, -w * 0.26]:
		var keg := HD2DLib.make_textured_cylinder(0.20, 0.22, 0.52, TEX_OAK, 0.82, 0.86)
		keg.position = Vector3(kx, 0.26, fz + 0.18)
		keg.visibility_range_end = MICRO_LOD_DIST
		inn.add_child(keg)

	# Warm amber tavern windows & double oak door
	var door := HD2DLib.make_textured_box(Vector3(1.16, 1.44, 0.12), TEX_OAK, 0.84, 0.86)
	door.position = Vector3(-0.12, 0.72, fz - 0.12)
	inn.add_child(door)
	_add_window(inn, Vector3(w * 0.30, 1.15, fz + 0.02), Vector2(0.72, 0.66), Color(1.0, 0.66, 0.22), 1.55)
	_add_window(inn, Vector3(w * 0.30, 2.38, fz + 0.04), Vector2(0.62, 0.60), Color(1.0, 0.68, 0.24), 1.35)
	_add_window(inn, Vector3(-w * 0.22, 2.24, fz - 0.10), Vector2(0.56, 0.56), Color(1.0, 0.68, 0.24), 1.35)
	return inn


static func _build_landmark_foundry(root: Node3D, center3: Vector3, w: float, d: float, yaw: float, handles: Dictionary) -> Node3D:
	var fnd := Node3D.new()
	fnd.name = "LandmarkMasterFoundry"
	fnd.position = center3
	fnd.rotation.y = yaw
	root.add_child(fnd)

	var soot_tint := Color(0.74, 0.68, 0.66)
	# 1. Sawtooth / clerestory soot-brick hall
	var main_h: float = 2.65
	var body := HD2DLib.make_textured_box(Vector3(w, main_h, d), TEX_BRICK, 0.68, 0.90, soot_tint)
	body.position = Vector3(0.0, main_h * 0.5, 0.0)
	fnd.add_child(body)

	# Clerestory monitor roof with glowing slag-heat vents
	var cler := HD2DLib.make_textured_box(Vector3(w * 0.84, 0.78, d * 0.44), TEX_BRICK, 0.74, 0.90, soot_tint)
	cler.position = Vector3(0.0, main_h + 0.39, -0.08)
	fnd.add_child(cler)
	var roof_cap := HD2DLib.make_textured_box(Vector3(w * 0.92, 0.22, d * 0.56), TEX_SLATE_ROOF, 0.76, 0.86)
	roof_cap.position = Vector3(0.0, main_h + 0.88, -0.08)
	fnd.add_child(roof_cap)
	var vent_glow := HD2DLib.make_color_box(Vector3(w * 0.72, 0.22, 0.06), Color(1.0, 0.46, 0.12), 0.28, Color(1.0, 0.50, 0.14), 1.8)
	vent_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vent_glow.position = Vector3(0.0, main_h + 0.44, d * 0.22 - 0.06)
	fnd.add_child(vent_glow)

	# 2. Twin tall iron-banded furnace chimneys
	for sx: float in [-w * 0.34, w * 0.34]:
		var chim := HD2DLib.make_textured_box(Vector3(0.78, 5.4, 0.78), TEX_BRICK, 0.74, 0.92, Color(0.64, 0.58, 0.56))
		chim.position = Vector3(sx, 2.7, -d * 0.32)
		fnd.add_child(chim)
		for by: float in [2.6, 3.8, 4.9]:
			var band := HD2DLib.make_color_box(Vector3(0.84, 0.09, 0.84), Color(0.16, 0.17, 0.20), 0.46, Color.BLACK, 0.0, 0.75)
			band.position = Vector3(sx, by, -d * 0.32)
			fnd.add_child(band)

	# 3. Glowing arched blast hearth on front (+Z) facade
	var fz: float = d * 0.5
	var hearth_arch := HD2DLib.make_textured_box(Vector3(1.65, 1.48, 0.32), TEX_STONE, 0.78, 0.90, Color(0.68, 0.66, 0.68))
	hearth_arch.position = Vector3(-w * 0.22, 0.74, fz + 0.10)
	fnd.add_child(hearth_arch)
	var hearth_glow := HD2DLib.make_color_box(Vector3(1.08, 0.94, 0.10), Color(0.98, 0.38, 0.08), 0.25, Color(1.0, 0.48, 0.12), 2.6)
	hearth_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hearth_glow.position = Vector3(-w * 0.22, 0.58, fz + 0.24)
	fnd.add_child(hearth_glow)
	handles["forge_glow"] = hearth_glow
	handles["forge_glow_pos"] = center3 + Vector3(-w * 0.22, 0.95, fz + 0.65).rotated(Vector3.UP, yaw)

	# 4. Iron crane gantry + outdoor copper boiler tank
	var gantry_post := HD2DLib.make_color_box(Vector3(0.14, 2.4, 0.14), Color(0.18, 0.20, 0.24), 0.48, Color.BLACK, 0.0, 0.72)
	gantry_post.position = Vector3(w * 0.36, 1.2, fz + 0.38)
	fnd.add_child(gantry_post)
	var gantry_arm := HD2DLib.make_color_box(Vector3(1.15, 0.12, 0.12), Color(0.18, 0.20, 0.24), 0.48, Color.BLACK, 0.0, 0.72)
	gantry_arm.position = Vector3(w * 0.36 - 0.42, 2.34, fz + 0.38)
	fnd.add_child(gantry_arm)
	var boiler := HD2DLib.make_textured_cylinder(0.36, 0.38, 0.88, TEX_GOLD, 0.78, 0.38, Color(0.84, 0.46, 0.24))
	boiler.position = Vector3(w * 0.22, 0.44, fz + 0.48)
	fnd.add_child(boiler)
	return fnd


static func _build_landmark_beguinage(root: Node3D, center3: Vector3, w: float, d: float, yaw: float) -> Node3D:
	var beg := Node3D.new()
	beg.name = "LandmarkBeguinageMotherhouse"
	beg.position = center3
	beg.rotation.y = yaw
	root.add_child(beg)

	# 1. Warm speklagen brick cloister motherhouse + steep slate roof
	var wall_h: float = 2.65
	var hall := HD2DLib.make_textured_box(Vector3(w, wall_h, d), TEX_SPEKLAGEN, 0.66, 0.88)
	hall.position = Vector3(0.0, wall_h * 0.5, 0.0)
	beg.add_child(hall)
	var roof_h: float = 1.95
	for ti in range(5):
		var frac: float = float(ti) / 5.0
		var slab := HD2DLib.make_textured_box(Vector3(w + 0.20, roof_h / 5.0 + 0.02, (d + 0.24) * (1.0 - frac * 0.84)), TEX_SLATE_ROOF, 0.70, 0.84)
		slab.position = Vector3(0.0, wall_h + (float(ti) + 0.5) * (roof_h / 5.0), 0.0)
		beg.add_child(slab)

	# 2. Chapel Bell-Cote turret on ridge
	var cote := HD2DLib.make_textured_box(Vector3(0.76, 1.35, 0.76), TEX_STONE, 0.78, 0.88)
	cote.position = Vector3(0.0, wall_h + roof_h + 0.45, 0.0)
	beg.add_child(cote)
	var c_spire := HD2DLib.make_textured_cylinder(0.04, 0.54, 1.25, TEX_SLATE_ROOF, 0.78, 0.84)
	c_spire.position = Vector3(0.0, wall_h + roof_h + 1.72, 0.0)
	beg.add_child(c_spire)
	var c_bell := _micro_box(beg, Vector3(0.24, 0.28, 0.24), Vector3(0.0, wall_h + roof_h + 0.42, 0.34), Color(0.88, 0.72, 0.28), 0.36, Color.BLACK, 0.0, 0.78)
	c_bell.visibility_range_end = 56.0

	# 3. Arched sandstone portal + raised herb beds + 3D clustered canopy trees
	var fz: float = d * 0.5
	var portal := HD2DLib.make_textured_box(Vector3(1.48, 1.88, 0.26), TEX_STONE, 0.80, 0.88, Color(1.02, 0.98, 0.88))
	portal.position = Vector3(0.0, 0.94, fz + 0.10)
	beg.add_child(portal)
	var door := HD2DLib.make_textured_box(Vector3(1.06, 1.56, 0.08), TEX_OAK, 0.86, 0.86)
	door.position = Vector3(0.0, 0.78, fz + 0.24)
	beg.add_child(door)

	for hx: float in [-w * 0.32, w * 0.32]:
		var bed := _micro_tex_box(beg, Vector3(1.18, 0.30, 0.56), Vector3(hx, 0.15, fz + 0.44), TEX_OAK, 0.84)
		bed.visibility_range_end = MICRO_LOD_DIST
		_micro_box(beg, Vector3(1.02, 0.16, 0.42), Vector3(hx, 0.34, fz + 0.44), Color(0.22, 0.50, 0.26), 0.90)
		_add_window(beg, Vector3(hx, 1.65, fz + 0.03), Vector2(0.56, 0.88), Color(1.0, 0.80, 0.42), 1.1)

	# Twin 3D clustered canopy cloister trees flanking the motherhouse
	for tx: float in [-w * 0.56, w * 0.56]:
		var trunk := HD2DLib.make_textured_cylinder(0.12, 0.18, 1.25, TEX_BARK, 0.82, 0.90)
		trunk.position = Vector3(tx, 0.625, fz + 0.35)
		beg.add_child(trunk)
		var c_main := HD2DLib.make_textured_cylinder(0.54, 0.68, 0.95, TEX_LEAF, 0.95, 0.88, Color(0.88, 0.98, 0.84))
		c_main.position = Vector3(tx, 1.55, fz + 0.35)
		beg.add_child(c_main)
		var c_top := HD2DLib.make_textured_cylinder(0.28, 0.50, 0.65, TEX_LEAF, 0.95, 0.86, Color(0.98, 1.06, 0.90))
		c_top.position = Vector3(tx, 2.20, fz + 0.35)
		beg.add_child(c_top)
	return beg


static func _build_landmark_vault(root: Node3D, center3: Vector3, w: float, d: float, yaw: float) -> Node3D:
	var vault := Node3D.new()
	vault.name = "LandmarkGhentVault"
	vault.position = center3
	vault.rotation.y = yaw
	root.add_child(vault)

	var v_tint := Color(0.78, 0.82, 0.88)
	var wall_h: float = 3.55
	var keep := HD2DLib.make_textured_box(Vector3(w, wall_h, d), TEX_STONE, 0.66, 0.90, v_tint)
	keep.position = Vector3(0.0, wall_h * 0.5, 0.0)
	vault.add_child(keep)

	# Heavy battered corner buttresses + square corner watch turrets
	for cx: float in [-w * 0.48, w * 0.48]:
		for cz: float in [-d * 0.48, d * 0.48]:
			var but := HD2DLib.make_textured_box(Vector3(0.72, wall_h + 0.95, 0.72), TEX_STONE, 0.72, 0.90, v_tint.darkened(0.08))
			but.position = Vector3(cx, (wall_h + 0.95) * 0.5, cz)
			vault.add_child(but)
			var cap := HD2DLib.make_textured_box(Vector3(0.84, 0.56, 0.84), TEX_SLATE_ROOF, 0.76, 0.84)
			cap.position = Vector3(cx, wall_h + 1.23, cz)
			vault.add_child(cap)

	# Hipped slate roof over strongroom
	for ti in range(4):
		var frac: float = float(ti) / 4.0
		var slab := HD2DLib.make_textured_box(Vector3(w * (1.0 - frac * 0.72), 0.38, d * (1.0 - frac * 0.72)), TEX_SLATE_ROOF, 0.70, 0.84)
		slab.position = Vector3(0.0, wall_h + 0.19 + float(ti) * 0.38, 0.0)
		vault.add_child(slab)

	# Iron-banded strongroom vault portal + crimson Inquisition banners
	var fz: float = d * 0.5
	var p_frame := HD2DLib.make_textured_box(Vector3(1.75, 2.05, 0.24), TEX_STONE, 0.78, 0.90, v_tint.darkened(0.12))
	p_frame.position = Vector3(0.0, 1.025, fz + 0.08)
	vault.add_child(p_frame)
	var iron_door := HD2DLib.make_color_box(Vector3(1.26, 1.72, 0.12), Color(0.20, 0.22, 0.26), 0.46, Color.BLACK, 0.0, 0.76)
	iron_door.position = Vector3(0.0, 0.88, fz + 0.18)
	vault.add_child(iron_door)
	for bx: float in [-w * 0.30, w * 0.30]:
		var ban := HD2DLib.make_color_box(Vector3(0.42, 1.25, 0.06), Color(0.68, 0.14, 0.16), 0.84)
		ban.position = Vector3(bx, 2.15, fz + 0.06)
		vault.add_child(ban)
		_add_window(vault, Vector3(bx, 2.95, fz + 0.03), Vector2(0.36, 0.62), Color(1.0, 0.62, 0.22), 1.2)
	return vault


# ==============================================================================
# 3. GUILD-PIT OCTAGONAL ARENA, KRAANLEI CRANE, SCHELDT COG & PATERSHOL BANNERS
# ==============================================================================

static func build_guild_pit_arena(root: Node3D, handles: Dictionary) -> void:
	var ring: Rect2 = GhentMapData.GUILD_PIT_RING_RECT
	var ctr2: Vector2 = GhentMapData.GUILD_PIT_CENTER
	var ctr3: Vector3 = to_3d(ctr2, 0.0)
	var rx: float = ring.size.x / (PX_PER_M * 2.0)
	var rz: float = ring.size.y / (PX_PER_M * 2.0)

	var arena := Node3D.new()
	arena.name = "LandmarkGuildPitArena"
	arena.position = ctr3
	root.add_child(arena)

	# 4-sided tiered timber spectator bleachers framing the sand ring (leaving N & E gates open!)
	var bleacher_specs: Array = [
		# [pos, size_x, size_z, rot_y]
		[Vector3(0.0, 0.0, rz + 1.55), rx * 1.65, 1.65, 0.0],        # South Grandstand
		[Vector3(-rx - 1.55, 0.0, 0.0), rz * 1.50, 1.65, PI * 0.5],  # West Bleachers
		[Vector3(-rx * 0.58, 0.0, -rz - 1.45), rx * 0.72, 1.45, PI], # NW Bleacher
		[Vector3(rx * 0.58, 0.0, -rz - 1.45), rx * 0.72, 1.45, PI],  # NE Bleacher
	]
	for bs in bleacher_specs:
		var bnode := Node3D.new()
		bnode.position = Vector3(bs[0])
		bnode.rotation.y = float(bs[3])
		arena.add_child(bnode)
		var bw: float = float(bs[1])
		for tier in range(3):
			var ty: float = 0.28 + float(tier) * 0.42
			var tz: float = -0.48 + float(tier) * 0.48
			var bench := HD2DLib.make_textured_box(Vector3(bw, 0.14, 0.44), TEX_OAK, 0.80, 0.86)
			bench.position = Vector3(0.0, ty, tz)
			bnode.add_child(bench)
			var riser := HD2DLib.make_textured_box(Vector3(bw - 0.12, ty, 0.10), TEX_TIMBER, 0.82, 0.88)
			riser.position = Vector3(0.0, ty * 0.5, tz - 0.16)
			bnode.add_child(riser)
		# Back safety railing
		var back_r := HD2DLib.make_textured_box(Vector3(bw, 0.10, 0.10), TEX_TIMBER, 0.82, 0.88)
		back_r.position = Vector3(0.0, 1.72, 0.68)
		bnode.add_child(back_r)

	# 4 Corner Banner Poles + Glowing Iron Arena Braziers
	var banner_cols: Array[Color] = [
		Color(0.76, 0.18, 0.18), Color(0.88, 0.68, 0.22),
		Color(0.18, 0.44, 0.28), Color(0.20, 0.34, 0.58),
	]
	var corners: Array[Vector2] = [
		Vector2(-rx - 0.35, -rz - 0.35),
		Vector2(rx + 0.35, -rz - 0.35),
		Vector2(-rx - 0.35, rz + 0.35),
		Vector2(rx + 0.35, rz + 0.35),
	]
	for ci in range(4):
		var c2: Vector2 = corners[ci]
		var pole := HD2DLib.make_textured_cylinder(0.06, 0.08, 3.6, TEX_TIMBER, 0.82, 0.88)
		pole.position = Vector3(c2.x, 1.8, c2.y)
		arena.add_child(pole)
		var pen := HD2DLib.make_color_box(Vector3(0.68, 1.05, 0.05), banner_cols[ci], 0.84)
		pen.position = Vector3(c2.x, 2.85, c2.y + 0.08)
		arena.add_child(pen)
		# Iron tripod brazier with burning coals
		var braz := HD2DLib.make_textured_cylinder(0.32, 0.18, 0.84, TEX_STONE, 0.80, 0.88, Color(0.22, 0.23, 0.26))
		braz.position = Vector3(c2.x * 0.90, 0.42, c2.y * 0.90)
		arena.add_child(braz)
		var flame := HD2DLib.make_color_box(Vector3(0.30, 0.28, 0.30), Color(1.0, 0.52, 0.12), 0.25, Color(1.0, 0.56, 0.16), 2.4)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = Vector3(c2.x * 0.90, 0.94, c2.y * 0.90)
		arena.add_child(flame)


static func build_kraanlei_crane(root: Node3D, pos2: Vector2, handles: Dictionary) -> void:
	var c_root := Node3D.new()
	c_root.name = "LandmarkKraanleiCrane"
	c_root.position = to_3d(pos2, 0.0)
	root.add_child(c_root)

	# Heavy stone quay plinth
	var plinth := HD2DLib.make_textured_box(Vector3(1.85, 0.46, 1.85), TEX_STONE, 0.78, 0.90)
	plinth.position = Vector3(0.0, 0.23, 0.0)
	c_root.add_child(plinth)

	# Octagonal timber treadwheel crane-house + steep shingled roof
	var house := HD2DLib.make_textured_cylinder(0.88, 0.94, 2.05, TEX_TIMBER, 0.76, 0.88)
	house.position = Vector3(0.0, 1.48, 0.0)
	c_root.add_child(house)
	var roof := HD2DLib.make_textured_cylinder(0.14, 1.12, 1.15, TEX_SLATE_ROOF, 0.78, 0.84)
	roof.position = Vector3(0.0, 3.06, 0.0)
	c_root.add_child(roof)

	# Visible wooden treadwheel drum projecting from the west cheek
	var wheel := HD2DLib.make_textured_cylinder(0.76, 0.76, 0.44, TEX_OAK, 0.82, 0.86)
	wheel.rotation.z = PI * 0.5
	wheel.position = Vector3(-0.92, 1.45, 0.0)
	c_root.add_child(wheel)
	var axle := HD2DLib.make_color_box(Vector3(0.68, 0.12, 0.12), Color(0.18, 0.20, 0.24), 0.46, Color.BLACK, 0.0, 0.72)
	axle.position = Vector3(-0.92, 1.45, 0.0)
	c_root.add_child(axle)

	# Rotating upper jib boom (`crane_jib_pivot`)
	var jib_piv := Node3D.new()
	jib_piv.name = "KraanleiCraneJibPivot"
	jib_piv.position = Vector3(0.0, 3.55, 0.0)
	c_root.add_child(jib_piv)

	var mast := HD2DLib.make_textured_cylinder(0.14, 0.18, 1.45, TEX_TIMBER, 0.82, 0.88)
	mast.position = Vector3(0.0, 0.25, 0.0)
	jib_piv.add_child(mast)
	var jib_arm := HD2DLib.make_textured_box(Vector3(3.35, 0.22, 0.22), TEX_OAK, 0.82, 0.86)
	jib_arm.position = Vector3(1.38, 0.56, 0.0)
	jib_arm.rotation.z = 0.28
	jib_piv.add_child(jib_arm)
	var strut := HD2DLib.make_textured_box(Vector3(1.75, 0.14, 0.14), TEX_TIMBER, 0.82, 0.88)
	strut.position = Vector3(0.78, -0.05, 0.0)
	strut.rotation.z = 0.56
	jib_piv.add_child(strut)
	var rope := HD2DLib.make_color_box(Vector3(0.055, 2.25, 0.055), Color(0.84, 0.70, 0.40), 0.76)
	rope.position = Vector3(2.90, -0.18, 0.0)
	jib_piv.add_child(rope)
	var hook := HD2DLib.make_color_box(Vector3(0.26, 0.24, 0.26), Color(0.22, 0.24, 0.28), 0.42, Color.BLACK, 0.0, 0.74)
	hook.position = Vector3(2.90, -1.36, 0.0)
	jib_piv.add_child(hook)

	handles["crane_jib_pivot"] = jib_piv


static func build_scheldt_cog(root: Node3D, handles: Dictionary) -> void:
	# Moored 3D Hanseatic River Cog at the Scheldt Smuggler Docks via HD2DShipBuilder
	var cog_anchor := Node3D.new()
	cog_anchor.name = "ScheldtHanseaticCog"
	cog_anchor.position = to_3d(Vector2(4160.0, 3980.0), WATER_Y + 0.06)
	cog_anchor.rotation.y = PI * 0.5
	cog_anchor.scale = Vector3(0.84, 0.84, 0.84)
	root.add_child(cog_anchor)

	var tmp_handles: Dictionary = {}
	var zero_fn := func(_p2d: Vector2, y_v: float) -> Vector3: return Vector3(0.0, y_v, 0.0)
	ShipBuilder.build_merchant_cog(cog_anchor, null, tmp_handles, PX_PER_M, 0.0, zero_fn)
	# Hide Bruges-specific gangplank/mooring hawser & furl sail slightly for moored river dock look
	var gp = tmp_handles.get("gangplank")
	if gp is Node3D:
		(gp as Node3D).visible = false
	var ml = tmp_handles.get("ship_moor_line")
	if ml is Node3D:
		(ml as Node3D).visible = false
	var sail = tmp_handles.get("ship_sail")
	if sail is Node3D:
		(sail as Node3D).scale = Vector3(1.0, 0.34, 1.0)
	cog_anchor.set_meta("batch_rigid_pivot", true)
	handles["scheldt_cog"] = cog_anchor


static func build_alley_banners(root: Node3D) -> void:
	var rope_col := Color(0.76, 0.64, 0.40)
	for span: Dictionary in GhentMapData.get_alley_banners():
		var p_from: Vector2 = Vector2(span["from"])
		var p_to: Vector2 = Vector2(span["to"])
		var h_m: float = float(span.get("height_m", 4.4))
		var cols: Array = span.get("colors", [Color(0.74, 0.22, 0.20), Color(0.92, 0.88, 0.78)])
		if cols.is_empty():
			continue

		var a3: Vector3 = to_3d(p_from, h_m)
		var b3: Vector3 = to_3d(p_to, h_m)
		var dist: float = a3.distance_to(b3)
		if dist < 0.25:
			continue
		var sag: float = clampf(dist * 0.09, 0.14, 0.52)
		var segs: int = clampi(int(round(dist / 0.85)), 4, 10)
		var dir_xz: Vector3 = Vector3(b3.x - a3.x, 0.0, b3.z - a3.z).normalized()
		var yaw: float = atan2(dir_xz.x, dir_xz.z) + PI * 0.5

		var prev_pt: Vector3 = a3
		for si in range(1, segs + 1):
			var t: float = float(si) / float(segs)
			var cur_pt: Vector3 = a3.lerp(b3, t)
			cur_pt.y -= sin(t * PI) * sag
			var cord := _make_beam_between(prev_pt, cur_pt, 0.036, rope_col, 0.88)
			cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cord.visibility_range_end = 52.0
			root.add_child(cord)

			if si < segs:
				var col: Color = Color(cols[(si - 1) % cols.size()])
				var bh: float = 0.62 if (si % 2 == 0) else 0.76
				var bw: float = clampf(dist / float(segs) * 0.68, 0.26, 0.54)
				var panel := HD2DLib.make_color_box(Vector3(bw, bh, 0.035), col, 0.88)
				panel.position = cur_pt + Vector3(0.0, -bh * 0.52, 0.0)
				panel.rotation.y = yaw
				panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				panel.visibility_range_end = MICRO_LOD_DIST
				root.add_child(panel)
			prev_pt = cur_pt
