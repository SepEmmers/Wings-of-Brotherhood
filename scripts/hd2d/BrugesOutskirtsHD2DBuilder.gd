extends RefCounted

## Procedural 3D diorama builder for Bruges Coastal Outskirts (`outskirts`).
## Converts the 2400x1140 coastal fenland, Zwin feeder canal, arched stone
## causeway bridge, Flemish brick Tollhouse, wayside cairn shrine, and pine
## groves into an Octopath-style HD-2D twilight stealth diorama.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")

const PX_PER_M := 48.0
const ORIGIN_2D := Vector2(1200.0, 570.0)
const WATER_Y := -0.78

const CANAL_RECT := Rect2(1152, 0, 96, 1140)
const BRIDGE_RECT := Rect2(1120, 496, 160, 96)
const TOLLHOUSE_RECT := Rect2(560, 260, 148, 124)
const SHRINE_RECT := Rect2(1540, 290, 96, 86)

const ROAD_RECTS: Array[Rect2] = [
	Rect2(0, 504, 1152, 112),
	Rect2(1248, 496, 620, 96),
	Rect2(1820, 464, 580, 112),
	Rect2(320, 560, 120, 580),
]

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
	if BRIDGE_RECT.has_point(p2d):
		return 0.08
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.09, 0.14, 0.28),
		Color(0.32, 0.35, 0.46),
		Color(0.20, 0.24, 0.34),
		0.76,
		Color(0.86, 0.88, 0.98),
		0.0032
	)

	_build_terrain_and_canal(root)
	_build_bridge_and_roads(root)
	_build_tollhouse_and_shrine(root, assets_ref, handles)
	_build_props_and_foliage(root, region_ref, assets_ref, handles)
	return handles


static func _add_ground_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_terrain_and_canal(root: Node3D) -> void:
	# Vast sunken Zwin feeder canal peat bed + expansive water channel
	_add_ground_slab(root, Rect2(1140, -1100, 120, 3400), -1.55, 0.40, TEX_PEAT, 0.48, Color(0.36, 0.40, 0.44))
	var water := HD2DLib.make_water_plane(
		Vector2(112.0 / PX_PER_M, 3400.0 / PX_PER_M),
		Color(0.04, 0.12, 0.20),
		Color(0.12, 0.26, 0.38),
		Color(0.34, 0.56, 0.66)
	)
	water.position = to_3d(Vector2(1200.0, 600.0), WATER_Y)
	root.add_child(water)

	# Expansive Flanders coastal fenland turf extending far beyond camera horizon
	_add_ground_slab(root, Rect2(-1400, -1100, 2552, 3400), 0.0, 1.85, TEX_MOSS, 0.50, Color(0.88, 0.94, 0.84))
	_add_ground_slab(root, Rect2(1248, -1100, 2552, 3400), 0.0, 1.85, TEX_MOSS, 0.50, Color(0.88, 0.94, 0.84))

	# Stone canal quay curbs along West (x=1152) & East (x=1248) banks
	for curb_x: float in [1146.0, 1242.0]:
		_add_ground_slab(root, Rect2(curb_x, -1100, 14, 1596), 0.016, 1.70, TEX_STONE, 0.72, Color(0.82, 0.84, 0.88))
		_add_ground_slab(root, Rect2(curb_x, 592, 14, 1708), 0.016, 1.70, TEX_STONE, 0.72, Color(0.82, 0.84, 0.88))

	# Distant northern treeline horizon silhouette cards
	var hor_tex := HD2DLib.load_png(TEX_HORIZON, false)
	for seg: float in [-28.0, -14.0, 0.0, 14.0, 28.0]:
		var card := Sprite3D.new()
		card.texture = hor_tex
		card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		card.pixel_size = 0.12
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.modulate = Color(0.58, 0.64, 0.76, 1.0)
		card.position = Vector3(seg, 3.0, -34.0)
		root.add_child(card)


static func _build_bridge_and_roads(root: Node3D) -> void:
	# Disjoint ground overlays at y_top = 0.018 (below y_lift = 0.034 contact shadows)
	var overlay_blockers: Array = [BRIDGE_RECT, CANAL_RECT]

	var cobble_rects: Array = [
		Rect2(0, 504, 380, 112),
		Rect2(TOLLHOUSE_RECT.position.x - 16.0, TOLLHOUSE_RECT.end.y - 4.0, TOLLHOUSE_RECT.size.x + 32.0, 46.0),
		Rect2(1072, 496, 80, 96),
		Rect2(1248, 496, 80, 96),
	]
	var clean_cobbles := MeshBatcher.make_disjoint_rects(cobble_rects, overlay_blockers)
	for cr: Rect2 in clean_cobbles:
		_add_ground_slab(root, cr, 0.018, 0.036, TEX_FLEMISH_COBBLE, 0.63)
	overlay_blockers.append_array(clean_cobbles)

	# Stone clearing around Wayside Cairn shrine
	var clean_shrine := MeshBatcher.make_disjoint_rects([SHRINE_RECT.grow(18.0)], overlay_blockers)
	for sr: Rect2 in clean_shrine:
		_add_ground_slab(root, sr, 0.018, 0.036, TEX_STONE, 0.68, Color(0.84, 0.86, 0.88))
	overlay_blockers.append_array(clean_shrine)

	# Flush dirt causeway road network (clipped against cobbles, canal & bridge)
	var clean_roads := MeshBatcher.make_disjoint_rects(ROAD_RECTS, overlay_blockers)
	for rd: Rect2 in clean_roads:
		_add_ground_slab(root, rd, 0.018, 0.036, TEX_DIRT, 0.58)

	# 3D stone arched causeway bridge across Zwin feeder canal (deck at y = 0.08)
	_add_ground_slab(root, BRIDGE_RECT, 0.08, 0.24, TEX_HARBOR_COBBLE, 0.68, Color(0.94, 0.94, 0.96))
	# Arched stone piers into the canal
	for px: float in [1136.0, 1244.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.42, 1.60, BRIDGE_RECT.size.y / PX_PER_M + 0.16), TEX_STONE, 0.72, 0.90)
		pier.position = to_3d(Vector2(px + 10.0, BRIDGE_RECT.get_center().y), -0.74)
		root.add_child(pier)
	# Bridge parapet stone curbs along North & South edges
	for py: float in [BRIDGE_RECT.position.y + 5.0, BRIDGE_RECT.end.y - 5.0]:
		var parapet := HD2DLib.make_textured_box(Vector3(BRIDGE_RECT.size.x / PX_PER_M, 0.34, 0.22), TEX_STONE, 0.78, 0.90)
		parapet.position = to_3d(Vector2(BRIDGE_RECT.get_center().x, py), 0.25)
		root.add_child(parapet)


static func _add_glowing_window(parent: Node3D, wall_pos: Vector3, win_sz: Vector2, emit_col: Color) -> void:
	# Dark timber frame -> Glowing glass pane -> Non-overlapping cross mullions
	var frame := HD2DLib.make_color_box(Vector3(win_sz.x + 0.14, win_sz.y + 0.14, 0.04), Color(0.18, 0.12, 0.08), 0.86)
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.020)
	parent.add_child(frame)

	var glass := HD2DLib.make_color_box(Vector3(win_sz.x, win_sz.y, 0.028), emit_col.darkened(0.25), 0.28, emit_col, 1.9, 0.05)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.056)
	parent.add_child(glass)

	var v_bar := HD2DLib.make_color_box(Vector3(0.05, win_sz.y + 0.04, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	v_bar.position = wall_pos + Vector3(0.0, 0.0, 0.082)
	parent.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.04, 0.05, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	h_bar.position = wall_pos + Vector3(0.0, 0.0, 0.106)
	parent.add_child(h_bar)


static func _build_tollhouse_and_shrine(root: Node3D, assets_ref, handles: Dictionary) -> void:
	# Flemish brick + plaster Tollhouse cottage trimmed to its exact 2D collider
	var th_rect := Rect2(568, 302, 132, 82)
	var b := Node3D.new()
	b.name = "TollhouseCottage"
	b.position = to_3d(th_rect.get_center(), 0.0)
	root.add_child(b)

	var w: float = th_rect.size.x / PX_PER_M
	var d: float = th_rect.size.y / PX_PER_M
	var wall_h := 2.15
	var roof_h := 1.30
	var plinth_h := 0.28
	var body_h := wall_h - plinth_h

	var plinth := HD2DLib.make_textured_box(Vector3(w + 0.10, plinth_h, d + 0.10), TEX_STONE, 0.75, 0.92)
	plinth.position = Vector3(0.0, plinth_h * 0.5, 0.0)
	b.add_child(plinth)

	var lower := HD2DLib.make_textured_box(Vector3(w, body_h * 0.52, d), TEX_BRICK, 0.65, 0.88)
	lower.position = Vector3(0.0, plinth_h + body_h * 0.26, 0.0)
	b.add_child(lower)

	var upper := HD2DLib.make_textured_box(Vector3(w + 0.08, body_h * 0.48, d + 0.08), TEX_PLASTER, 0.62, 0.85)
	upper.position = Vector3(0.0, plinth_h + body_h * 0.76, 0.0)
	b.add_child(upper)

	# Multi-tier pitched clay tile roof with tidy overhang
	var tiers := 6
	var tier_h := roof_h / float(tiers)
	for ti in range(tiers):
		var frac := float(ti) / float(tiers)
		var span_z := (d + 0.20) * (1.0 - frac * 0.84)
		var slab := HD2DLib.make_textured_box(Vector3(maxf(0.4, w - 0.06), tier_h, maxf(0.28, span_z)), TEX_CLAY_ROOF, 0.68, 0.84)
		slab.position = Vector3(0.0, wall_h + (float(ti) + 0.5) * tier_h, 0.0)
		b.add_child(slab)

	# Crow-stepped brick gables at West & East ends
	var step_h := roof_h / 4.0
	for gx: float in [-w * 0.5 - 0.01, w * 0.5 + 0.01]:
		for si in range(4):
			var sw := d * (0.86 - float(si) * 0.20)
			var step_m := HD2DLib.make_textured_box(Vector3(0.20, step_h, maxf(0.30, sw)), TEX_BRICK, 0.75, 0.88)
			step_m.position = Vector3(gx, wall_h + (float(si) + 0.5) * step_h, 0.0)
			b.add_child(step_m)

	# Oak doorway & warm glowing windows
	var door_f := HD2DLib.make_textured_box(Vector3(0.88, 1.55, 0.08), TEX_TIMBER, 0.85, 0.86)
	door_f.position = Vector3(0.0, 0.775, d * 0.5 + 0.045)
	b.add_child(door_f)

	for wx: float in [-w * 0.30, w * 0.30]:
		_add_glowing_window(b, Vector3(wx, wall_h * 0.54, d * 0.5 + 0.042), Vector2(0.52, 0.68), Color(1.0, 0.74, 0.32))

	var chim := HD2DLib.make_textured_box(Vector3(0.48, roof_h * 0.85, 0.48), TEX_BRICK, 0.80, 0.90)
	chim.position = Vector3(-w * 0.28, wall_h + roof_h * 0.62, -d * 0.16)
	b.add_child(chim)
	var smk := HD2DLib.make_smoke_particles(Vector3(0.20, 0.12, 0.20), 16)
	smk.position = chim.position + Vector3(0.0, roof_h * 0.48, 0.0)
	b.add_child(smk)

	handles["tollhouse_glow_pos"] = to_3d(Vector2(TOLLHOUSE_RECT.get_center().x, TOLLHOUSE_RECT.end.y + 12.0), 1.35)

	# Wayside Stone Cairn shrine
	var shrine_base := HD2DLib.make_textured_box(Vector3(1.55, 0.28, 1.35), TEX_STONE, 0.80, 0.92)
	shrine_base.position = to_3d(SHRINE_RECT.get_center(), 0.14)
	root.add_child(shrine_base)
	if assets_ref != null:
		var cairn_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_cairn_stone.png"), "prop_cairn_stone.png", 0.056)
		cairn_spr.position = to_3d(SHRINE_RECT.get_center(), 0.28)
		root.add_child(cairn_spr)

	# West Gate stone piers at (8, 480) & (8, 600)
	for py: float in [480.0, 600.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.68, 2.35, 0.68), TEX_STONE, 0.78, 0.90)
		pier.position = to_3d(Vector2(14.0, py), 1.175)
		root.add_child(pier)
		var cap := HD2DLib.make_textured_box(Vector3(0.82, 0.34, 0.82), TEX_SLATE_ROOF, 0.80, 0.86)
		cap.position = to_3d(Vector2(14.0, py), 2.52)
		root.add_child(cap)


static func _build_props_and_foliage(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if assets_ref == null:
		handles["lantern_specs"] = []
		return

	# 22 cover props
	var cover_specs: Array = region_ref.COVER_SPECS if region_ref != null else []
	for cs in cover_specs:
		var cr: Rect2 = cs["rect"]
		var tname: String = str(cs["tex"])
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, 0.050)
		var cpos: Vector2 = cr.get_center()
		pspr.position = to_3d(cpos, ground_y_at(cpos))
		root.add_child(pspr)

	# 40 pine trees
	var pine_positions: Array = region_ref.PINE_POSITIONS if region_ref != null else []
	for tp in pine_positions:
		var p2 := Vector2(tp)
		var ts := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_pine_tree.png", "prop_pine_dark.png"), "prop_pine_tree.png", 0.068)
		ts.position = to_3d(p2, ground_y_at(p2))
		root.add_child(ts)

	# 3 milestones
	for mp: Vector2 in [Vector2(152, 492), Vector2(458, 636), Vector2(2180, 456)]:
		var ms := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_milestone.png"), "prop_milestone.png", 0.052)
		ms.position = to_3d(mp, ground_y_at(mp))
		root.add_child(ms)

	# 6 lantern posts -> bulb visuals + candidate specs for 6-slot light pooler (NO static OmniLight3Ds)
	var lantern_pts: Array = region_ref.lanterns if region_ref != null else [
		Vector2(136, 492), Vector2(714, 370), Vector2(1118, 488),
		Vector2(1282, 598), Vector2(1588, 378), Vector2(2220, 456),
	]
	var lspecs: Array = []
	for li in range(lantern_pts.size()):
		var lp := Vector2(lantern_pts[li])
		var gy_l := ground_y_at(lp)
		var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_lantern.png"), "prop_lantern.png", 0.048, true, 0.22)
		lspr.position = to_3d(lp, gy_l)
		root.add_child(lspr)
		var flame_y := gy_l + 17.0 * 0.048
		var bulb := HD2DLib.make_soft_glow_halo(to_3d(lp, flame_y), 0.44, Color(1.0, 0.76, 0.34), 0.28)
		root.add_child(bulb)
		lspecs.append({
			"pos": to_3d(lp, flame_y + 0.06),
			"bulb": bulb,
			"color": Color(1.0, 0.78, 0.38),
			"energy": 2.65,
			"range": 9.2,
			"attenuation": 1.50,
			"flicker_phase": float(li) * 1.15,
			"flicker_amp": 0.07,
		})
	handles["lantern_specs"] = lspecs
