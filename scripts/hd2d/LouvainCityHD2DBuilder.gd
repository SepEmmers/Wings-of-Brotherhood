extends RefCounted

## Procedural 3D diorama builder for Circular Louvain ("De Kuip", `louvain`, 2100x2100).
## Converts the medieval Brabant city into an Octopath-style HD-2D miniature with
## sunken River Dijle reaches & Vismarkt inner harbor, 3 stone bridges, octagonal
## Gobertange sandstone ring-wall & 16 wall towers, 4 Poorten & 2 Waterpoorten,
## Abbey Cloister & animated portcullis/vent/lever, Het Stadhuis, Sint-Pieterskerk
## (with dynamic crowned spire & hoist crane), De Lakenhalle, Bell-Foundry,
## sculpted Grote Markt stone fountain, and 17 pooled lantern lights.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const LouvainMapData := preload("res://scripts/regions/LouvainCityMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1050.0, 1050.0)
const WATER_Y := -0.80

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_HARBOR_COBBLE := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_FLAGSTONE := "res://assets/hd2d/textures/tex_cobble_flagstone.png"
const TEX_LIMESTONE := "res://assets/hd2d/textures/tex_limestone_ashlar.png"
const TEX_SHINGLES := "res://assets/hd2d/textures/tex_wood_shingles.png"
const TEX_IRON := "res://assets/hd2d/textures/tex_wrought_iron.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_woven_canvas.png"
const TEX_BURLAP := "res://assets/hd2d/textures/tex_burlap_weave.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_CLAY_ROOF := "res://assets/hd2d/textures/tex_clay_roof.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_SPEKLAGEN := "res://assets/hd2d/textures/tex_louvain_speklagen.png"
const TEX_TRACERY := "res://assets/hd2d/textures/tex_gothic_tracery.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"

static var _cached_bridges: Array[Rect2] = []
static var _cached_waters: Array[Rect2] = []


static func ground_y_at(p2d: Vector2) -> float:
	if _cached_bridges.is_empty():
		for br: Dictionary in LouvainMapData.get_bridges():
			_cached_bridges.append(Rect2(br["rect"]))
	if _cached_waters.is_empty():
		_cached_waters.assign(LouvainMapData.get_water_rects())
	for br_r: Rect2 in _cached_bridges:
		if br_r.has_point(p2d):
			return 0.08
	for w: Rect2 in _cached_waters:
		if w.has_point(p2d):
			return WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, _region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = root.get_meta("open_world_chunk", false)
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.24, 0.36, 0.58),
			Color(0.62, 0.66, 0.74),
			Color(0.46, 0.48, 0.56),
			1.06,
			Color(1.0, 0.93, 0.82),
			0.0025
		)
	else:
		handles["env_pack"] = {}

	_build_ground_and_dijle(root, is_ow)
	_build_bridges(root)
	_build_fortifications(root, handles)
	_build_city_buildings(root, handles)
	_build_landmarks_and_props(root, assets_ref, handles)
	_build_river_barges(root, handles)
	return handles


static func _add_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = maxf(0.05, rect.size.x / PX_PER_M)
	var d: float = maxf(0.05, rect.size.y / PX_PER_M)
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material(cobble_rects: Array, water_rects: Array, out_roads: Array) -> ShaderMaterial:
	var splat_rect := Rect2(-240.0, -240.0, 2580.0, 2580.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 256)

	# Ch 1 (G): Organic Brabant countryside mottling outside De Kuip
	sc.paint_mottle(1, 0.64, 0.0055, 0.48, 719)
	sc.erase_rect(Rect2(146, 146, 1808, 1808), 1, 36.0, 22.0)

	# Ch 2 (B): Intra-muros Flemish cobblestone core
	for cr: Rect2 in cobble_rects:
		sc.paint_rect(cr, 2, 1.0, 18.0, 12.0)

	# Ch 0 (R): City roads & outward Poort approach roads
	var all_roads: Array = []
	all_roads.append_array(LouvainMapData.get_roads())
	all_roads.append_array(out_roads)
	for rd: Rect2 in all_roads:
		sc.erase_rect(rd, 2, 20.0, 14.0)
		sc.paint_rect(rd, 0, 1.0, 36.0, 22.0)

	# Ch 3 (A): Sandstone civic & abbey plazas
	for pl: Dictionary in LouvainMapData.get_plazas():
		var pr: Rect2 = pl["rect"]
		sc.erase_rect(pr, 2, 20.0, 14.0)
		sc.erase_rect(pr, 0, 20.0, 14.0)
		sc.paint_rect(pr, 3, 1.0, 26.0, 18.0)

	# Garden lawns cleanly blend back to lush grass
	for lawn: Rect2 in LouvainMapData.get_garden_lawns():
		sc.erase_rect(lawn, 2, 36.0, 24.0)
		sc.erase_rect(lawn, 0, 36.0, 24.0)
		sc.erase_rect(lawn, 3, 36.0, 24.0)

	for wr: Rect2 in water_rects:
		sc.erase_rect(wr, 2, 14.0, 6.0)
		sc.erase_rect(wr, 0, 14.0, 6.0)

	return TerrainSplat.create_material(sc.build_texture(false), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_HARBOR_COBBLE,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_FLEMISH_COBBLE,
		"tex_a": TEX_FLAGSTONE,
		"tint_base": Color(0.86, 0.92, 0.78),
		"tint_r": Color(0.95, 0.93, 0.90),
		"tint_g": Color(0.82, 0.89, 0.76),
		"tint_b": Color(0.98, 0.94, 0.88),
		"tint_a": Color(1.02, 0.96, 0.86),
		"uv_base": 0.46,
		"uv_r": 0.60,
		"uv_g": 0.44,
		"uv_b": 0.56,
		"uv_a": 0.54,
		"side_layer": 3,
		"wet_layer": 0,
		"wobble_world_m": 0.30,
		"edge_noise_amp": 0.30,
		"blend_sharpness": 0.40,
		"fusion_softness": 0.48,
		"seam_tint_amp": 0.12,
		"dist_anti_moire": 0.70,
		"macro_var_amp": 0.11,
	})


static func _build_ground_and_dijle(root: Node3D, is_ow: bool = false) -> void:
	# Deep Dijle peat seabed extending across surrounding Brabant countryside
	var bed_rect := Rect2(0, 0, 2100, 2100) if is_ow else Rect2(-1600, -1600, 5300, 5300)
	_add_slab(root, bed_rect, -1.65, 0.40, TEX_PEAT, 0.45, Color(0.32, 0.38, 0.42))

	# Broad Brabant countryside surrounding meadows split cleanly around the Dijle river channel (x: 436..560)
	# and clipped against the intra-muros cobblestone core rectangles so the city isn't drawn twice.
	var meadow_tint := Color(0.84, 0.90, 0.76)
	var cobble_tint := Color(0.98, 0.94, 0.88)
	var cobble_rects: Array = [
		Rect2(146, 596, 290, 908),
		Rect2(560, 146, 944, 1808),
		Rect2(1504, 596, 450, 908),
		Rect2(436, 248, 20, 452),
		Rect2(540, 248, 20, 452),
		Rect2(436, 1348, 20, 504),
		Rect2(540, 1348, 20, 504),
	]
	for step_i in range(6):
		var frac := float(step_i + 1) / 7.0
		var inset := int(roundf(450.0 * frac))
		var span_y := int(roundf(450.0 / 7.0)) + 4
		var nw_x0 := maxi(146, 596 - inset)
		if nw_x0 < 436:
			cobble_rects.append(Rect2(nw_x0, 146 + step_i * 64, 436 - nw_x0, span_y))
		cobble_rects.append(Rect2(1504, 146 + step_i * 64, inset, span_y))
		var sw_x0 := maxi(146, 146 + inset)
		if sw_x0 < 436:
			cobble_rects.append(Rect2(sw_x0, 1504 + step_i * 64, 436 - sw_x0, span_y))
		cobble_rects.append(Rect2(1504, 1504 + step_i * 64, 450 - inset, span_y))

	var water_rects := LouvainMapData.get_water_rects()
	var bridge_rects: Array = []
	for br: Dictionary in LouvainMapData.get_bridges():
		bridge_rects.append(Rect2(br["rect"]))
	var quay_rim_rects: Array = [
		Rect2(448, 248, 8, 452), Rect2(540, 248, 8, 452),
		Rect2(428, 784, 8, 202), Rect2(560, 784, 8, 202),
		Rect2(448, 1094, 8, 166), Rect2(540, 1094, 8, 166),
		Rect2(448, 1348, 8, 504), Rect2(540, 1348, 8, 504),
	]
	var out_roads: Array = [
		Rect2(0, 996, 168, 88),
		Rect2(1932, 996, 168, 88),
		Rect2(1004, 0, 92, 168),
		Rect2(1002, 1932, 96, 168),
	]
	var splat_mat := _build_splat_material(cobble_rects, water_rects, out_roads)

	var moss_blockers: Array = []
	moss_blockers.append_array(water_rects)
	moss_blockers.append_array(cobble_rects)
	moss_blockers.append_array(quay_rim_rects)
	var raw_moss: Array = [
		Rect2(0, 0, 436, 2100),
		Rect2(560, 0, 1540, 2100),
		Rect2(436, 0, 20, 700), Rect2(540, 0, 20, 700),
		Rect2(436, 1094, 20, 166), Rect2(540, 1094, 20, 166),
		Rect2(436, 1348, 20, 752), Rect2(540, 1348, 20, 752),
	] if is_ow else [
		Rect2(-1600, -1600, 5300, 1600),
		Rect2(-1600, 2100, 5300, 1600),
		Rect2(-1600, 0, 2036, 2100),
		Rect2(560, 0, 3140, 2100),
		Rect2(436, 0, 20, 700), Rect2(540, 0, 20, 700),
		Rect2(436, 1094, 20, 166), Rect2(540, 1094, 20, 166),
		Rect2(436, 1348, 20, 752), Rect2(540, 1348, 20, 752),
	]
	var splat_slabs: Array[MeshInstance3D] = []
	for mr: Rect2 in MeshBatcher.make_disjoint_rects(raw_moss, moss_blockers):
		var m_slab := _add_slab(root, mr, 0.0, 1.70, TEX_MOSS, 0.46, meadow_tint)
		m_slab.material_override = splat_mat
		m_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splat_slabs.append(m_slab)

	var clean_cobble := MeshBatcher.make_disjoint_rects(cobble_rects, water_rects)
	for cr: Rect2 in clean_cobble:
		var c_slab := _add_slab(root, cr, 0.0, 1.70, TEX_FLEMISH_COBBLE, 0.56, cobble_tint)
		c_slab.material_override = splat_mat
		c_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splat_slabs.append(c_slab)
	MeshBatcher.merge_shared_shader_meshes(root, splat_slabs, splat_mat, "LouvainTerrainSplatMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Stone quay embankment rims lining the intra-muros Dijle & Vismarkt harbor
	for qr: Rect2 in quay_rim_rects:
		_add_slab(root, qr, 0.028, 1.70, TEX_LIMESTONE, 0.68, Color(0.92, 0.88, 0.80))

	# Animated shader water planes for Dijle reaches & Vismarkt inner harbor
	for wr: Rect2 in water_rects:
		var water := HD2DLib.make_water_plane(
			Vector2(wr.size.x / PX_PER_M, wr.size.y / PX_PER_M),
			Color(0.05, 0.14, 0.21),
			Color(0.11, 0.27, 0.37),
			Color(0.36, 0.58, 0.68)
		)
		water.position = to_3d(wr.get_center(), WATER_Y)
		root.add_child(water)

	# Architectural brick paths cleanly elevated >= 0.024m above 0.0 ground
	var overlay_blockers: Array = []
	overlay_blockers.append_array(water_rects)
	overlay_blockers.append_array(bridge_rects)
	overlay_blockers.append_array(quay_rim_rects)
	var clean_brick := MeshBatcher.make_disjoint_rects(LouvainMapData.get_brick_paths(), overlay_blockers)
	for bp: Rect2 in clean_brick:
		_add_slab(root, bp, 0.024, 0.05, TEX_BRICK, 0.62, Color(0.96, 0.88, 0.84))

	# 3D treeline perimeter ridges at +-55m (no 2D horizon sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 55.0, 55.0, Color(0.11, 0.17, 0.16))


static func _build_bridges(root: Node3D) -> void:
	for br: Dictionary in LouvainMapData.get_bridges():
		var r: Rect2 = br["rect"]
		# Main dressed flagstone bridge deck at y = 0.08
		_add_slab(root, r, 0.08, 0.28, TEX_FLAGSTONE, 0.72, Color(0.96, 0.93, 0.87))
		# Low dressed Gobertange limestone parapets on North & South non-walk sides
		_add_slab(root, Rect2(r.position.x, r.position.y, r.size.x, 8.0), 0.34, 0.26, TEX_LIMESTONE, 0.82, Color(0.96, 0.92, 0.84))
		_add_slab(root, Rect2(r.position.x, r.end.y - 8.0, r.size.x, 8.0), 0.34, 0.26, TEX_LIMESTONE, 0.82, Color(0.96, 0.92, 0.84))


static func _build_fortifications(root: Node3D, handles: Dictionary) -> void:
	var sand_tint := Color(1.00, 0.94, 0.83)
	var wall_h := 2.40

	# Cardinal Gobertange limestone ring-wall segments
	for wr: Rect2 in LouvainMapData.get_cardinal_walls():
		var wm := HD2DLib.make_textured_box(Vector3(wr.size.x / PX_PER_M, wall_h, wr.size.y / PX_PER_M), TEX_LIMESTONE, 0.66, 0.88, sand_tint)
		wm.position = to_3d(wr.get_center(), wall_h * 0.5)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(wr.size.x / PX_PER_M + 0.08, 0.18, wr.size.y / PX_PER_M + 0.08), TEX_LIMESTONE, 0.80, 0.90, Color(0.98, 0.94, 0.86))
		coping.position = to_3d(wr.get_center(), wall_h + 0.09)
		root.add_child(coping)

	# 45-degree diagonal Gobertange sandstone ramparts (spanning corners cleanly, open over Dijle Waterpoorts)
	var oct := LouvainMapData.get_octagonal_vertices()
	var diag_pairs := [
		{"a": oct[0], "b": oct[7], "skip_dijle": true},
		{"a": oct[1], "b": oct[2], "skip_dijle": false},
		{"a": oct[6], "b": oct[5], "skip_dijle": true},
		{"a": oct[3], "b": oct[4], "skip_dijle": false},
	]
	for spec: Dictionary in diag_pairs:
		var a: Vector2 = spec["a"]
		var b: Vector2 = spec["b"]
		var skip_d: bool = bool(spec["skip_dijle"])
		if skip_d:
			# Split cleanly around Dijle x=440..556
			var t_w := (440.0 - a.x) / (b.x - a.x)
			var t_e := (556.0 - a.x) / (b.x - a.x)
			var t_lo := clampf(minf(t_w, t_e), 0.0, 1.0)
			var t_hi := clampf(maxf(t_w, t_e), 0.0, 1.0)
			if t_lo > 0.03:
				_add_angled_wall_segment(root, a, a.lerp(b, t_lo), wall_h, sand_tint)
			if t_hi < 0.97:
				_add_angled_wall_segment(root, a.lerp(b, t_hi), b, wall_h, sand_tint)
		else:
			_add_angled_wall_segment(root, a, b, wall_h, sand_tint)

	# 16 Cylindrical Gobertange limestone wall towers w/ slate cones
	for tp: Vector2 in LouvainMapData.get_wall_towers():
		var cyl := HD2DLib.make_textured_cylinder(0.82, 0.88, 3.65, TEX_LIMESTONE, 0.68, 0.88, sand_tint)
		cyl.position = to_3d(tp, 1.825)
		root.add_child(cyl)
		var roof := HD2DLib.make_textured_cylinder(0.10, 0.98, 1.45, TEX_SLATE_ROOF, 0.72, 0.84)
		roof.position = to_3d(tp, 4.35)
		root.add_child(roof)

	# 4 Poorten arch gatehouses
	for po: Dictionary in LouvainMapData.get_poorts():
		var r: Rect2 = po["rect"]
		var is_h: bool = String(po["tex"]) == "prop_louvain_poort_h.png"
		var gate_r := Rect2(r.get_center() - Vector2(72, 24), Vector2(144, 48)) if is_h else Rect2(r.get_center() - Vector2(24, 72), Vector2(48, 144))
		_build_3d_arch_gate(root, gate_r, "gatehouse", TEX_LIMESTONE)

	# 2 Dijle Waterpoorten spanning NW & SW river gaps
	for wp: Vector2 in LouvainMapData.get_watergates():
		var wg_r := Rect2(wp - Vector2(64, 22), Vector2(128, 44))
		_build_3d_arch_gate(root, wg_r, "watergate", TEX_LIMESTONE)

	# Abbey Cloister enclosure walls
	for aw: Rect2 in LouvainMapData.get_abbey_walls():
		var awm := HD2DLib.make_textured_box(Vector3(aw.size.x / PX_PER_M, 2.15, aw.size.y / PX_PER_M), TEX_LIMESTONE, 0.68, 0.88, sand_tint)
		awm.position = to_3d(aw.get_center(), 1.075)
		root.add_child(awm)
		var acap := HD2DLib.make_textured_box(Vector3(aw.size.x / PX_PER_M + 0.06, 0.16, aw.size.y / PX_PER_M + 0.06), TEX_LIMESTONE, 0.80, 0.90)
		acap.position = to_3d(aw.get_center(), 2.23)
		root.add_child(acap)

	# Animated iron Abbey portcullis (ABBEY_GATE_RECT)
	var ag: Rect2 = LouvainMapData.ABBEY_GATE_RECT
	for sx: float in [-ag.size.x * 0.5 / PX_PER_M - 0.18, ag.size.x * 0.5 / PX_PER_M + 0.18]:
		var pier := HD2DLib.make_textured_box(Vector3(0.38, 2.55, 0.78), TEX_LIMESTONE, 0.72, 0.88, sand_tint)
		pier.position = to_3d(ag.get_center(), 1.275) + Vector3(sx, 0.0, 0.0)
		root.add_child(pier)
	var lintel := HD2DLib.make_textured_box(Vector3(ag.size.x / PX_PER_M + 0.72, 0.42, 0.76), TEX_LIMESTONE, 0.75, 0.88, sand_tint)
	lintel.position = to_3d(ag.get_center(), 2.34)
	root.add_child(lintel)

	var port_root := Node3D.new()
	port_root.position = to_3d(ag.get_center(), 0.0)
	root.add_child(port_root)
	var pw := ag.size.x / PX_PER_M
	for bi in range(7):
		var bx := -pw * 0.42 + (pw * 0.84) * (float(bi) / 6.0)
		var bar := HD2DLib.make_textured_box(Vector3(0.08, 1.95, 0.08), TEX_IRON, 1.4, 0.50)
		bar.position = Vector3(bx, 0.98, 0.0)
		port_root.add_child(bar)
	for ry: float in [0.45, 1.05, 1.65]:
		var rail := HD2DLib.make_textured_box(Vector3(pw * 0.92, 0.07, 0.10), TEX_IRON, 1.4, 0.52)
		rail.position = Vector3(0.0, ry, 0.0)
		port_root.add_child(rail)
	handles["abbey_portcullis"] = port_root
	handles["abbey_portcullis_base_y"] = 0.0

	# Drain grate (ABBEY_VENT_POS) & Lever arm (ABBEY_LEVER_POS)
	var vp: Vector2 = LouvainMapData.ABBEY_VENT_POS
	var grate_frame := HD2DLib.make_textured_box(Vector3(0.76, 0.52, 1.12), TEX_IRON, 1.3, 0.58)
	grate_frame.position = to_3d(vp, 0.26)
	root.add_child(grate_frame)
	for gi: float in [-0.22, -0.07, 0.07, 0.22]:
		var gbar := HD2DLib.make_textured_box(Vector3(0.05, 0.44, 1.18), TEX_IRON, 1.4, 0.52)
		gbar.position = to_3d(vp, 0.28) + Vector3(gi, 0.0, 0.0)
		root.add_child(gbar)
	var vent_halo := HD2DLib.make_soft_glow_halo(to_3d(vp + Vector2(0, 12), 0.32), 0.55, Color(0.98, 0.80, 0.34), 0.32)
	root.add_child(vent_halo)
	handles["abbey_vent_halo"] = vent_halo

	var lp: Vector2 = LouvainMapData.ABBEY_LEVER_POS
	var lbase := HD2DLib.make_textured_box(Vector3(0.36, 0.24, 0.36), TEX_LIMESTONE, 0.85, 0.90)
	lbase.position = to_3d(lp, 0.12)
	root.add_child(lbase)
	var larm_pivot := Node3D.new()
	larm_pivot.position = to_3d(lp, 0.24)
	root.add_child(larm_pivot)
	var lrod := HD2DLib.make_textured_box(Vector3(0.07, 0.62, 0.07), TEX_IRON, 1.4, 0.54)
	lrod.position = Vector3(0.0, 0.31, 0.0)
	larm_pivot.add_child(lrod)
	var lknob := HD2DLib.make_color_box(Vector3(0.14, 0.14, 0.14), Color(0.76, 0.24, 0.20), 0.65)
	lknob.position = Vector3(0.0, 0.62, 0.0)
	larm_pivot.add_child(lknob)
	handles["abbey_lever_pivot"] = larm_pivot

	# South Gate Barricade (SOUTH_GATE_BARRICADE_RECT)
	var sb: Rect2 = LouvainMapData.SOUTH_GATE_BARRICADE_RECT
	var bar_node := Node3D.new()
	bar_node.position = to_3d(sb.get_center(), 0.0)
	root.add_child(bar_node)
	var sb_w := sb.size.x / PX_PER_M
	for si in range(5):
		var sx := -sb_w * 0.40 + (sb_w * 0.80) * (float(si) / 4.0)
		var post := HD2DLib.make_textured_box(Vector3(0.16, 1.15, 0.22), TEX_TIMBER, 0.85, 0.88)
		post.position = Vector3(sx, 0.575, 0.0)
		bar_node.add_child(post)
	var cross_beam := HD2DLib.make_textured_box(Vector3(sb_w * 0.94, 0.18, 0.18), TEX_TIMBER, 0.85, 0.88)
	cross_beam.position = Vector3(0.0, 0.72, 0.0)
	bar_node.add_child(cross_beam)
	handles["south_barricade"] = bar_node


static func _add_angled_wall_segment(root: Node3D, a: Vector2, b: Vector2, wall_h: float, tint: Color) -> void:
	var mid := (a + b) * 0.5
	var diff := (b - a) / PX_PER_M
	var seg_len := diff.length()
	if seg_len < 0.1:
		return
	var ang := atan2(diff.x, diff.y)
	var wm := HD2DLib.make_textured_box(Vector3(1.0, wall_h, seg_len), TEX_LIMESTONE, 0.66, 0.88, tint)
	wm.position = to_3d(mid, wall_h * 0.5)
	wm.rotation.y = ang
	root.add_child(wm)
	var coping := HD2DLib.make_textured_box(Vector3(1.08, 0.18, seg_len + 0.08), TEX_LIMESTONE, 0.80, 0.90)
	coping.position = to_3d(mid, wall_h + 0.09)
	coping.rotation.y = ang
	root.add_child(coping)


static func _build_3d_arch_gate(root: Node3D, r: Rect2, kind: String, wall_tex: String) -> void:
	var horiz: bool = r.size.x >= r.size.y
	var pier_h: float = 3.10 if kind == "gatehouse" else 2.80
	var span_w: float = r.size.x / PX_PER_M
	var span_d: float = r.size.y / PX_PER_M
	var c3: Vector3 = to_3d(r.get_center(), 0.0)

	if horiz:
		var pier_w: float = maxf(0.45, span_w * 0.26)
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
		for bi: float in [-0.42, 0.0, 0.42]:
			var bar := HD2DLib.make_textured_box(Vector3(0.06, 0.42, 0.06), TEX_IRON, 1.4, 0.52)
			bar.position = c3 + Vector3(bi, pier_h - 1.05, 0.0)
			root.add_child(bar)
	else:
		var pier_d: float = maxf(0.45, span_d * 0.26)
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
		for bi: float in [-0.42, 0.0, 0.42]:
			var bar := HD2DLib.make_textured_box(Vector3(0.06, 0.42, 0.06), TEX_IRON, 1.4, 0.52)
			bar.position = c3 + Vector3(0.0, pier_h - 1.05, bi)
			root.add_child(bar)


static func _add_glowing_window(parent: Node3D, wall_pos: Vector3, win_sz: Vector2, _emit_col: Color, _energy: float = 0.78) -> void:
	var frame := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.14, win_sz.y + 0.14, 0.05), TEX_LIMESTONE, 0.90, 0.88)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.025)
	parent.add_child(frame)
	var glass := MeshInstance3D.new()
	glass.mesh = MeshBatcher.make_uv_box_mesh(Vector3(win_sz.x, win_sz.y, 0.04), 1.40)
	glass.material_override = BuildingComposer.get_dusk_window_mat(1)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.065)
	parent.add_child(glass)
	var v_bar := HD2DLib.make_color_box(Vector3(0.045, win_sz.y + 0.03, 0.04), Color(0.16, 0.10, 0.07), 0.86)
	v_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v_bar.position = wall_pos + Vector3(0.0, 0.0, 0.095)
	parent.add_child(v_bar)


static func _build_stepped_gable(
	parent: Node3D,
	rect: Rect2,
	wall_h: float,
	roof_h: float,
	wall_tex: String,
	roof_tex: String,
	half_timber_upper: bool = false,
	window_emissive: Color = Color(0.96, 0.72, 0.34),
	tex_name: String = ""
) -> Node3D:
	var foot := Rect2(
		rect.position.x + 12.0,
		rect.position.y + rect.size.y * 0.34,
		maxf(48.0, rect.size.x - 24.0),
		maxf(44.0, rect.size.y * 0.62)
	)
	var w: float = foot.size.x / PX_PER_M
	var d: float = foot.size.y / PX_PER_M
	return BuildingComposer.build(
		parent,
		to_3d(foot.get_center(), 0.0),
		w,
		wall_h,
		roof_h,
		d,
		tex_name,
		wall_tex,
		roof_tex,
		half_timber_upper,
		window_emissive
	)


static func _build_city_buildings(root: Node3D, handles: Dictionary) -> void:
	for b: Dictionary in LouvainMapData.get_buildings():
		var tname: String = String(b["tex"])
		var r: Rect2 = b["rect"]
		var foot_w: float = maxf(48.0, r.size.x - 24.0) / PX_PER_M
		var foot_d: float = maxf(44.0, r.size.y * 0.62) / PX_PER_M

		match tname:
			"bldg_louvain_stadhuis.png":
				# Ornate Brabant Gothic Het Stadhuis w/ corner turrets, buttresses & gable pinnacles
				var hall := _build_stepped_gable(root, r, 3.2, 1.85, TEX_TRACERY, TEX_SLATE_ROOF, false, Color(0.98, 0.78, 0.36), tname)
				HD2DLib.add_landmark_turrets_and_buttresses(hall, Vector3(foot_w, 3.2, foot_d), TEX_TRACERY, TEX_SLATE_ROOF, 4, true)
				for px: float in [-foot_w * 0.46, -foot_w * 0.16, foot_w * 0.16, foot_w * 0.46]:
					for pz: float in [-foot_d * 0.45, foot_d * 0.45]:
						var pin := HD2DLib.make_textured_cylinder(0.05, 0.14, 1.65, TEX_TRACERY, 0.80, 0.88)
						pin.position = Vector3(px, 3.95, pz)
						hall.add_child(pin)

			"bldg_louvain_st_peters.png":
				# Massive Brabant Gothic Sint-Pieterskerk w/ corner turrets, buttresses & dynamic crowned spire
				var nave := _build_stepped_gable(root, r, 3.6, 2.1, TEX_TRACERY, TEX_SLATE_ROOF, false, Color(0.98, 0.74, 0.36), tname)
				HD2DLib.add_landmark_turrets_and_buttresses(nave, Vector3(foot_w, 3.6, foot_d), TEX_TRACERY, TEX_SLATE_ROOF, 4, false)
				var west_work := HD2DLib.make_textured_box(Vector3(2.8, 5.4, 2.6), TEX_TRACERY, 0.68, 0.88)
				west_work.position = Vector3(0.0, 2.7, -0.45)
				nave.add_child(west_work)
				_add_glowing_window(nave, Vector3(0.0, 2.3, foot_d * 0.5), Vector2(1.35, 1.75), Color(0.96, 0.58, 0.26), 0.86)

				# Crowned spire (visible when GameState.louvain_mason_done)
				var spire_node := Node3D.new()
				spire_node.position = Vector3(0.0, 5.4, -0.45)
				nave.add_child(spire_node)
				var lantern := HD2DLib.make_textured_box(Vector3(1.9, 2.2, 1.9), TEX_TRACERY, 0.72, 0.88)
				lantern.position = Vector3(0.0, 1.1, 0.0)
				spire_node.add_child(lantern)
				var cone := HD2DLib.make_textured_cylinder(0.08, 1.18, 3.6, TEX_SLATE_ROOF, 0.74, 0.84)
				cone.position = Vector3(0.0, 4.0, 0.0)
				spire_node.add_child(cone)
				handles["st_peters_crowned_spire"] = spire_node

				# Unfinished hoist crane (visible when NOT GameState.louvain_mason_done)
				var crane_node := Node3D.new()
				crane_node.name = "StPetersHoistCrane"
				crane_node.position = Vector3(0.0, 5.4, -0.45)
				nave.add_child(crane_node)
				var mast := HD2DLib.make_textured_box(Vector3(0.24, 2.6, 0.24), TEX_TIMBER, 0.80, 0.88)
				mast.position = Vector3(0.0, 1.3, 0.0)
				crane_node.add_child(mast)
				var jib := HD2DLib.make_textured_box(Vector3(2.4, 0.18, 0.18), TEX_TIMBER, 0.80, 0.88)
				jib.position = Vector3(0.8, 2.35, 0.0)
				jib.rotation.z = 0.22
				crane_node.add_child(jib)
				handles["st_peters_hoist_crane"] = crane_node

			"bldg_louvain_lakenhalle.png":
				# De Lakenhalle & 1425 University
				var lhall := _build_stepped_gable(root, r, 2.95, 1.65, TEX_TRACERY, TEX_SLATE_ROOF, true, Color(0.98, 0.76, 0.36), tname)
				HD2DLib.add_landmark_turrets_and_buttresses(lhall, Vector3(foot_w, 2.95, foot_d), TEX_TRACERY, TEX_SLATE_ROOF, 2, true)
				var turret := HD2DLib.make_textured_box(Vector3(1.2, 1.8, 1.2), TEX_SPEKLAGEN, 0.72, 0.88)
				turret.position = Vector3(0.0, 4.9, 0.0)
				lhall.add_child(turret)

			"bldg_louvain_foundry.png":
				# Bell-Foundry w/ tall brick furnace chimney & glowing embers
				var fnd := _build_stepped_gable(root, r, 2.35, 1.25, TEX_BRICK, TEX_CLAY_ROOF, false, Color(0.98, 0.56, 0.20), tname)
				var chim := HD2DLib.make_textured_box(Vector3(0.76, 3.6, 0.76), TEX_BRICK, 0.75, 0.88)
				chim.position = Vector3(foot_w * 0.30, 3.0, -foot_d * 0.20)
				fnd.add_child(chim)
				var smk := HD2DLib.make_smoke_particles(Vector3(0.18, 0.12, 0.18), 8)
				smk.position = Vector3(foot_w * 0.30, 4.95, -foot_d * 0.20)
				fnd.add_child(smk)

			"bldg_louvain_abbey.png":
				# Abbey Cathedral inside Cloister + morning god-ray light shafts
				var abb := _build_stepped_gable(root, r, 3.1, 1.8, TEX_TRACERY, TEX_SLATE_ROOF, false, Color(0.96, 0.64, 0.28), tname)
				HD2DLib.add_landmark_turrets_and_buttresses(abb, Vector3(foot_w, 3.1, foot_d), TEX_TRACERY, TEX_SLATE_ROOF, 2, false)
				var belfry := HD2DLib.make_textured_box(Vector3(1.4, 2.6, 1.4), TEX_TRACERY, 0.72, 0.88)
				belfry.position = Vector3(0.0, 5.2, -0.3)
				abb.add_child(belfry)
				var bspire := HD2DLib.make_textured_cylinder(0.08, 0.78, 2.1, TEX_SLATE_ROOF, 0.75, 0.84)
				bspire.position = Vector3(0.0, 7.55, -0.3)
				abb.add_child(bspire)
				_add_glowing_window(abb, Vector3(0.0, 2.0, foot_d * 0.5), Vector2(1.10, 1.45), Color(0.96, 0.56, 0.26), 0.85)
				for rx_off: float in [-1.8, 0.0, 1.8]:
					abb.add_child(HD2DLib.make_god_ray_beam(Vector3(rx_off, 2.2, foot_d * 0.5 + 1.8), 3.6, 0.75, Color(1.0, 0.90, 0.62, 0.09)))

			_:
				var is_timber: bool = tname in ["city_leuven_tavern_6a.png", "city_leuven_bakery_5a.png", "city_leuven_cottage_4c.png", "city_leuven_house_4b.png", "city_louvain_dyer_5b.png"]
				var is_slate: bool = tname in ["city_leuven_manor_7a.png", "city_leuven_garrison_7c.png", "city_louvain_scholar_5a.png", "city_leuven_begijnhof_5a.png"]
				var wall_t: String = TEX_PLASTER if tname == "city_leuven_cottage_4c.png" else TEX_SPEKLAGEN
				var roof_t: String = TEX_SLATE_ROOF if is_slate else TEX_CLAY_ROOF
				var wh: float = 2.40 if tname in ["city_leuven_manor_7a.png", "city_leuven_garrison_7c.png"] else 1.95
				var rh: float = 1.25 if wh > 2.2 else 1.04
				_build_stepped_gable(root, r, wh, rh, wall_t, roof_t, is_timber, Color(0.96, 0.72, 0.34), tname)


static func _build_landmarks_and_props(root: Node3D, assets_ref, handles: Dictionary) -> void:
	# 1. Grote Markt Sculpted 3D Gobertange Limestone Fountain (no flat billboard)
	var fpos: Vector2 = LouvainMapData.FOUNTAIN_POS
	var f_basin := HD2DLib.make_textured_cylinder(1.02, 1.08, 0.44, TEX_LIMESTONE, 0.80, 0.88, Color(0.98, 0.94, 0.86))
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

	var f_shaft := HD2DLib.make_textured_cylinder(0.22, 0.30, 0.68, TEX_LIMESTONE, 0.78, 0.88, Color(0.98, 0.94, 0.86))
	f_shaft.position = to_3d(fpos, 0.62)
	root.add_child(f_shaft)
	var f_bowl := HD2DLib.make_textured_cylinder(0.46, 0.20, 0.18, TEX_LIMESTONE, 0.80, 0.88, Color(0.98, 0.94, 0.86))
	f_bowl.position = to_3d(fpos, 0.98)
	root.add_child(f_bowl)
	var f_finial := HD2DLib.make_textured_cylinder(0.07, 0.14, 0.36, TEX_LIMESTONE, 0.80, 0.88, Color(0.98, 0.94, 0.86))
	f_finial.position = to_3d(fpos, 1.24)
	root.add_child(f_finial)

	var f_center3 := to_3d(fpos, 0.0)
	for js in [
		[Vector3(0.28, 0.72, 0.0), Vector3(0.0, 0.0, 0.52)],
		[Vector3(-0.28, 0.72, 0.0), Vector3(0.0, 0.0, -0.52)],
		[Vector3(0.0, 0.72, 0.28), Vector3(-0.52, 0.0, 0.0)],
		[Vector3(0.0, 0.72, -0.28), Vector3(0.52, 0.0, 0.0)],
	]:
		var jet := HD2DLib.make_color_box(Vector3(0.05, 0.44, 0.05), Color(0.62, 0.88, 0.98), 0.18, Color(0.46, 0.80, 0.96), 0.45)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.position = f_center3 + Vector3(js[0])
		jet.rotation = Vector3(js[1])
		root.add_child(jet)

	# 2. Street & Garden Props
	for pr: Dictionary in LouvainMapData.get_prop_placements():
		var tname: String = String(pr["tex"])
		var p2: Vector2 = Rect2(pr["rect"]).get_center()
		var ps: float = 0.058 if tname == "prop_lime_tree.png" else 0.048
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, ps)
		pspr.position = to_3d(p2, ground_y_at(p2))
		root.add_child(pspr)

	# 3. Special Quest Props (static + dynamic handles)
	var static_specials: Array[Dictionary] = [
		{"tex": "prop_foundry_gantry.png", "pos": LouvainMapData.FOUNDRY_WINCH_POS},
		{"tex": "prop_clay_bank.png", "pos": LouvainMapData.CLAY_BANK_POS},
		{"tex": "prop_herb_cauldron.png", "pos": LouvainMapData.HERBALIST_SLUICE_POS},
		{"tex": "prop_crate.png", "pos": LouvainMapData.CONFISCATED_CHEST_POS},
		{"tex": "prop_milestone.png", "pos": LouvainMapData.SOUTH_SIGN_POS},
	]
	for sp: Dictionary in static_specials:
		var sptex: String = String(sp["tex"])
		var sppos: Vector2 = Vector2(sp["pos"])
		var sspr := HD2DLib.make_sprite3d(assets_ref.get_tex(sptex), sptex, 0.048)
		sspr.position = to_3d(sppos, ground_y_at(sppos))
		root.add_child(sspr)

	var crane_prop := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_foundry_gantry.png"), "prop_foundry_gantry.png", 0.048)
	crane_prop.name = "MasonCraneProp"
	crane_prop.position = to_3d(LouvainMapData.MASON_CRANE_POS, ground_y_at(LouvainMapData.MASON_CRANE_POS))
	root.add_child(crane_prop)
	handles["mason_crane_prop"] = crane_prop

	var stone_crate := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_gobertange_crate.png", "prop_crate.png"), "prop_gobertange_crate.png", 0.048)
	stone_crate.position = to_3d(LouvainMapData.MASON_STONE_POS, ground_y_at(LouvainMapData.MASON_STONE_POS))
	root.add_child(stone_crate)
	handles["mason_stone_spr"] = stone_crate

	var bell_mould := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_bell_mould.png"), "prop_bell_mould.png", 0.048)
	bell_mould.position = to_3d(LouvainMapData.BELL_MOULD_POS, ground_y_at(LouvainMapData.BELL_MOULD_POS))
	root.add_child(bell_mould)
	handles["bell_mould_spr"] = bell_mould

	# 4. Chimney Smoke Plumes on Bakery & Guild Tavern
	for cp: Vector2 in [Vector2(692, 540), Vector2(310, 1110)]:
		var smk := HD2DLib.make_smoke_particles(Vector3(0.20, 0.14, 0.20), 8)
		smk.position = to_3d(cp, 3.65)
		root.add_child(smk)

	# 5. Lantern Posts + glass-aligned soft additive halos (ZERO make_glow_bulb orbs)
	var lspecs: Array = []
	var lpts := LouvainMapData.get_lantern_positions()
	for li in range(lpts.size()):
		var lp: Vector2 = lpts[li]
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


static func _build_river_barges(root: Node3D, handles: Dictionary) -> void:
	var barge_nodes: Array[Node3D] = []
	for bt: Dictionary in LouvainMapData.get_river_barges():
		var r: Rect2 = bt["rect"]
		var has_cargo: bool = String(bt["tex"]).contains("cargo")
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
			var sack := HD2DLib.make_textured_cylinder(0.15, 0.21, 0.40, TEX_BURLAP, 1.30, 0.92, Color(0.94, 0.88, 0.76))
			sack.position = Vector3(0.24, 0.50, -0.18)
			sack.rotation_degrees = Vector3(10.0, 14.0, -8.0)
			b_node.add_child(sack)
			var cask := HD2DLib.make_textured_cylinder(0.18, 0.20, 0.48, TEX_OAK, 0.96, 0.86, Color(0.76, 0.58, 0.38))
			cask.position = Vector3(-0.24, 0.56, 0.18)
			b_node.add_child(cask)
			var tarp := HD2DLib.make_textured_box(Vector3(minf(bw, bd) * 0.48, 0.28, minf(bw, bd) * 0.44), TEX_CANVAS, 0.95, 0.90, Color(0.84, 0.78, 0.66))
			tarp.position = Vector3(0.0, 0.48, 0.0)
			b_node.add_child(tarp)

		barge_nodes.append(b_node)
	handles["barge_nodes"] = barge_nodes
