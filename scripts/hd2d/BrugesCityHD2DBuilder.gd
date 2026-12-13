extends RefCounted

## Procedural 3D diorama builder for the Walled City of Bruges (`bruges_city`).
## Converts the 2880x2160 medieval Flemish city into a multi-level Octopath-style
## HD-2D miniature with sunken Reien canals & outer moat, stone bridges, curtain
## walls & 3D arched gatehouses, stepped-gable Flemish houses, Belfry, Cathedral,
## De Burg Keep, Beguinage, Grote Markt fountain & bread oven, and 6 praam barges.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const BrugesCityMapDataScript := preload("res://scripts/regions/BrugesCityMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1440.0, 1080.0)
const WATER_Y := -0.82

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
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
const TEX_TRACERY := "res://assets/hd2d/textures/tex_gothic_tracery.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"

static var _cached_bridge_walks: Array[Rect2] = []
static var _cached_canals: Array[Rect2] = []
static var _praam_hull_mesh: ArrayMesh = null
static var _praam_deck_mesh: ArrayMesh = null
static var _praam_cargo_burlap_mesh: ArrayMesh = null
static var _praam_cargo_oak_mesh: ArrayMesh = null
static var _praam_cargo_iron_mesh: ArrayMesh = null
static var _praam_cargo_canvas_mesh: ArrayMesh = null


static func ground_y_at(p2d: Vector2) -> float:
	if _cached_bridge_walks.is_empty():
		for br: Dictionary in BrugesCityMapDataScript.get_bridge_placements():
			_cached_bridge_walks.append(Rect2(br["walk"]))
	if _cached_canals.is_empty():
		_cached_canals.assign(BrugesCityMapDataScript.get_canal_rects())
	for bw: Rect2 in _cached_bridge_walks:
		if bw.has_point(p2d):
			return 0.08
	for c: Rect2 in _cached_canals:
		if c.has_point(p2d):
			return WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = bool(root.get_meta("open_world_chunk", false))
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.24, 0.38, 0.60),
			Color(0.62, 0.68, 0.76),
			Color(0.46, 0.50, 0.56),
			1.04,
			Color(1.0, 0.94, 0.84),
			0.0024
		)

	_build_ground_and_canals(root, is_ow)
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


static func _build_splat_material(canal_rects: Array) -> ShaderMaterial:
	var splat_rect := Rect2(-240.0, -240.0, 3360.0, 2640.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 288, 224)

	# Ch 1 (G): Organic Flanders countryside mottling outside the city walls
	sc.paint_mottle(1, 0.64, 0.005, 0.48, 613)
	sc.erase_rect(Rect2(72, 72, 2736, 1976), 1, 36.0, 14.0)

	# Ch 2 (B): Paved Flemish cobblestone interior + cobble/quay plazas
	var west_quad := Rect2(72, 72, 848, 1976)
	var ne_quad := Rect2(1016, 72, 1792, 748)
	var se_quad := Rect2(1016, 916, 1792, 1132)
	for quad: Rect2 in [west_quad, ne_quad, se_quad]:
		sc.paint_rect(quad, 2, 1.0, 18.0, 12.0)

	# Ch 0 (R): Main avenues & promenades
	for rd: Rect2 in BrugesCityMapDataScript.get_road_network():
		sc.erase_rect(rd, 2, 20.0, 14.0)
		sc.paint_rect(rd, 0, 1.0, 36.0, 22.0)

	# Ch 3 (A): Flagstone bailey & plazas
	for pl: Dictionary in BrugesCityMapDataScript.get_plaza_placements():
		var pr: Rect2 = pl["rect"]
		if String(pl.get("style", "cobble")) == "flagstone":
			sc.erase_rect(pr, 2, 20.0, 14.0)
			sc.erase_rect(pr, 0, 20.0, 14.0)
			sc.paint_rect(pr, 3, 1.0, 26.0, 18.0)

	# Garden lawns cleanly blend back to mossy grass (base) + soft tuft mottle
	for lawn: Rect2 in BrugesCityMapDataScript.get_garden_lawns():
		sc.erase_rect(lawn, 2, 36.0, 24.0)
		sc.erase_rect(lawn, 0, 36.0, 24.0)
		sc.erase_rect(lawn, 3, 36.0, 24.0)

	for c: Rect2 in canal_rects:
		sc.erase_rect(c, 2, 14.0, 6.0)
		sc.erase_rect(c, 0, 14.0, 6.0)

	return TerrainSplat.create_material(sc.build_texture(false), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_HARBOR_COBBLE,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_FLEMISH_COBBLE,
		"tex_a": TEX_FLAGSTONE,
		"tint_base": Color(0.88, 0.94, 0.82),
		"tint_r": Color(0.95, 0.94, 0.92),
		"tint_g": Color(0.84, 0.90, 0.78),
		"tint_b": Color(1.00, 0.98, 0.94),
		"tint_a": Color(0.93, 0.92, 0.90),
		"uv_base": 0.48,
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


static func _build_ground_and_canals(root: Node3D, is_ow: bool = false) -> void:
	# Deep canal & moat peat seabed (clamped strictly to [0..2880, 0..2160] in open-world)
	var seabed_rect := Rect2(0, 0, 2880, 2160) if is_ow else Rect2(-1800, -1500, 6480, 5160)
	_add_slab(root, seabed_rect, -1.65, 0.40, TEX_PEAT, 0.45, Color(0.34, 0.40, 0.44))

	var canal_rects := BrugesCityMapDataScript.get_canal_rects()
	var splat_mat := _build_splat_material(canal_rects)

	# Broad Flanders countryside meadows surrounding the outer moat (standalone only)
	var splat_slabs: Array[MeshInstance3D] = []
	if not is_ow:
		for mr: Rect2 in [
			Rect2(-1800, -1500, 6480, 1500),
			Rect2(-1800, 2160, 6480, 1500),
			Rect2(-1800, 0, 1800, 2160),
			Rect2(2880, 0, 1800, 2160),
		]:
			var m_slab := _add_slab(root, mr, 0.0, 1.70, TEX_MOSS, 0.46, Color(0.84, 0.90, 0.78))
			m_slab.material_override = splat_mat
			m_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			splat_slabs.append(m_slab)

	# Paved Flemish cobblestone interior split cleanly around the inner Reien canals
	var west_quad := Rect2(72, 72, 848, 1976)
	var ne_quad := Rect2(1016, 72, 1792, 748)
	var se_quad := Rect2(1016, 916, 1792, 1132)
	for quad: Rect2 in [west_quad, ne_quad, se_quad]:
		var c_slab := _add_slab(root, quad, 0.0, 1.70, TEX_FLEMISH_COBBLE, 0.56)
		c_slab.material_override = splat_mat
		c_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splat_slabs.append(c_slab)
	MeshBatcher.merge_shared_shader_meshes(root, splat_slabs, splat_mat, "BrugesTerrainSplatMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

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
		_add_slab(root, qr, 0.025, 1.70, TEX_LIMESTONE, 0.68, Color(0.88, 0.87, 0.86))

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

	# Oak wharf aprons along West Kraanrei Quay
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
		_add_slab(root, ar, 0.024, 0.05, TEX_OAK, 0.68)

	# 3D treeline horizon perimeter ridges (no 2D sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 64.0, 58.0, Color(0.11, 0.16, 0.18))


static func _build_bridges_and_winches(root: Node3D, assets_ref) -> void:
	for br: Dictionary in BrugesCityMapDataScript.get_bridge_placements():
		var r: Rect2 = br["rect"]
		var horiz: bool = r.size.x > r.size.y
		# Main dressed flagstone bridge deck at y = 0.08
		_add_slab(root, r, 0.08, 0.28, TEX_FLAGSTONE, 0.72, Color(0.95, 0.94, 0.90))
		# Low dressed limestone parapets on the two non-walk sides
		if horiz:
			_add_slab(root, Rect2(r.position.x, r.position.y, r.size.x, 8.0), 0.34, 0.26, TEX_LIMESTONE, 0.82, Color(0.94, 0.92, 0.88))
			_add_slab(root, Rect2(r.position.x, r.end.y - 8.0, r.size.x, 8.0), 0.34, 0.26, TEX_LIMESTONE, 0.82, Color(0.94, 0.92, 0.88))
		else:
			_add_slab(root, Rect2(r.position.x, r.position.y, 8.0, r.size.y), 0.34, 0.26, TEX_LIMESTONE, 0.82, Color(0.94, 0.92, 0.88))
			_add_slab(root, Rect2(r.end.x - 8.0, r.position.y, 8.0, r.size.y), 0.34, 0.26, TEX_LIMESTONE, 0.82, Color(0.94, 0.92, 0.88))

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
		var wall_tex: String = TEX_BRICK if is_beguinage else TEX_LIMESTONE

		match kind:
			"wall":
				if is_beguinage:
					wall_rects_beg.append(r)
				else:
					wall_rects_std.append(r)

			"tower_round":
				non_wall_rects.append(r)
				var rad: float = maxf(r.size.x, r.size.y) / (PX_PER_M * 2.0)
				var cyl := HD2DLib.make_textured_cylinder(rad, rad * 1.06, 3.6, TEX_LIMESTONE, 0.68, 0.88, Color(0.92, 0.90, 0.87))
				cyl.position = to_3d(r.get_center(), 1.8)
				root.add_child(cyl)
				var roof := HD2DLib.make_textured_cylinder(0.12, rad * 1.15, 1.35, TEX_SLATE_ROOF, 0.72, 0.84)
				roof.position = to_3d(r.get_center(), 4.275)
				root.add_child(roof)

			"tower_square":
				non_wall_rects.append(r)
				var tw: float = r.size.x / PX_PER_M
				var td: float = r.size.y / PX_PER_M
				var sq := HD2DLib.make_textured_box(Vector3(tw, 3.5, td), TEX_LIMESTONE, 0.68, 0.88, Color(0.92, 0.90, 0.87))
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
		var wm := HD2DLib.make_textured_box(Vector3(ww, 2.45, wd), TEX_LIMESTONE, 0.65, 0.88, Color(0.92, 0.90, 0.87))
		wm.position = to_3d(wr.get_center(), 1.225)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.18, wd), TEX_LIMESTONE, 0.80, 0.90, Color(0.96, 0.94, 0.90))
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
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.18, wd), TEX_LIMESTONE, 0.80, 0.90, Color(0.96, 0.94, 0.90))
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
		var keystone := HD2DLib.make_textured_box(Vector3(0.36, 0.32, span_d + 0.06), TEX_LIMESTONE, 0.82, 0.90, Color(0.96, 0.94, 0.90))
		keystone.position = c3 + Vector3(0.0, pier_h - 0.84, 0.0)
		root.add_child(keystone)
		for bi: float in [-0.42, 0.0, 0.42]:
			var bar := HD2DLib.make_textured_box(Vector3(0.06, 0.42, 0.06), TEX_IRON, 1.4, 0.52)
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
		var keystone := HD2DLib.make_textured_box(Vector3(span_w + 0.06, 0.32, 0.36), TEX_LIMESTONE, 0.82, 0.90, Color(0.96, 0.94, 0.90))
		keystone.position = c3 + Vector3(0.0, pier_h - 0.84, 0.0)
		root.add_child(keystone)
		for bi: float in [-0.42, 0.0, 0.42]:
			var bar := HD2DLib.make_textured_box(Vector3(0.06, 0.42, 0.06), TEX_IRON, 1.4, 0.52)
			bar.position = c3 + Vector3(0.0, pier_h - 1.05, bi)
			root.add_child(bar)


static func _add_glowing_window(parent: Node3D, wall_pos: Vector3, win_sz: Vector2, _emit_col: Color, _energy: float = 0.78) -> void:
	var frame := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.14, win_sz.y + 0.14, 0.05), TEX_LIMESTONE, 0.90, 0.88)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.020)
	parent.add_child(frame)

	var glass := MeshInstance3D.new()
	glass.mesh = MeshBatcher.make_uv_box_mesh(Vector3(win_sz.x, win_sz.y, 0.028), 1.40)
	glass.material_override = BuildingComposer.get_dusk_window_mat(0)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.056)
	parent.add_child(glass)

	var v_bar := HD2DLib.make_color_box(Vector3(0.045, win_sz.y + 0.03, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	v_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v_bar.position = wall_pos + Vector3(0.0, 0.0, 0.082)
	parent.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.03, 0.045, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	h_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	window_emissive: Color = Color(0.96, 0.72, 0.34),
	tex_name: String = ""
) -> Node3D:
	# Align 3D mass to exact walkable collider footprint so streets stay wide & airy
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


static func _build_city_buildings(root: Node3D) -> void:
	for b: Dictionary in BrugesCityMapDataScript.get_city_buildings():
		var tname: String = String(b["tex"])
		var r: Rect2 = b["rect"]
		match tname:
			"bldg_bruges_belfry.png":
				var hall := _build_stepped_gable(root, r, 3.0, 1.4, TEX_BRICK, TEX_SLATE_ROOF, false, Color(0.98, 0.76, 0.36), tname)
				var bw: float = maxf(48.0, r.size.x - 24.0) / PX_PER_M
				var bd: float = maxf(44.0, r.size.y * 0.62) / PX_PER_M
				HD2DLib.add_landmark_turrets_and_buttresses(hall, Vector3(bw, 3.0, bd), TEX_TRACERY, TEX_SLATE_ROOF, 4, false)
				var tower := HD2DLib.make_textured_box(Vector3(2.55, 5.2, 2.55), TEX_TRACERY, 0.65, 0.88)
				tower.position = Vector3(0.0, 5.2, -0.25)
				hall.add_child(tower)
				var lantern := HD2DLib.make_textured_box(Vector3(1.85, 1.9, 1.85), TEX_TRACERY, 0.72, 0.88)
				lantern.position = Vector3(0.0, 8.75, -0.25)
				hall.add_child(lantern)
				var crown := HD2DLib.make_textured_cylinder(0.18, 1.25, 1.55, TEX_SLATE_ROOF, 0.75, 0.84)
				crown.position = Vector3(0.0, 10.45, -0.25)
				hall.add_child(crown)
				_add_glowing_window(hall, Vector3(0.0, 6.4, 1.04), Vector2(0.85, 0.85), Color(0.98, 0.78, 0.38), 0.85)

			"bldg_bruges_cathedral.png":
				var cath := _build_stepped_gable(root, r, 3.3, 1.85, TEX_TRACERY, TEX_SLATE_ROOF, false, Color(0.98, 0.74, 0.36), tname)
				var cw: float = maxf(48.0, r.size.x - 24.0) / PX_PER_M
				var cd: float = maxf(44.0, r.size.y * 0.62) / PX_PER_M
				HD2DLib.add_landmark_turrets_and_buttresses(cath, Vector3(cw, 3.3, cd), TEX_TRACERY, TEX_SLATE_ROOF, 4, false)
				var spire_base := HD2DLib.make_textured_box(Vector3(2.2, 4.0, 2.2), TEX_TRACERY, 0.68, 0.88)
				spire_base.position = Vector3(0.0, 5.2, -0.45)
				cath.add_child(spire_base)
				var spire := HD2DLib.make_textured_cylinder(0.10, 1.15, 3.2, TEX_SLATE_ROOF, 0.72, 0.84)
				spire.position = Vector3(0.0, 8.8, -0.45)
				cath.add_child(spire)
				_add_glowing_window(cath, Vector3(0.0, 2.15, cd * 0.5), Vector2(1.25, 1.65), Color(0.96, 0.54, 0.26), 0.85)

			"bldg_bruges_keep.png":
				var keep := _build_stepped_gable(root, r, 3.3, 1.45, TEX_TRACERY, TEX_SLATE_ROOF, false, Color(0.98, 0.70, 0.30), tname)
				var kw: float = maxf(48.0, r.size.x - 24.0) / PX_PER_M
				var kd: float = maxf(44.0, r.size.y * 0.62) / PX_PER_M
				HD2DLib.add_landmark_turrets_and_buttresses(keep, Vector3(kw, 3.3, kd), TEX_LIMESTONE, TEX_SLATE_ROOF, 4, true)

			"bldg_beguinage_court.png":
				var beg := _build_stepped_gable(root, r, 2.55, 1.75, TEX_BRICK, TEX_SLATE_ROOF, true, Color(0.98, 0.76, 0.38), tname)
				var cote := HD2DLib.make_textured_box(Vector3(0.65, 1.15, 0.65), TEX_LIMESTONE, 0.78, 0.88)
				cote.position = Vector3(0.0, 4.6, 0.0)
				beg.add_child(cote)
				var cote_cap := HD2DLib.make_textured_cylinder(0.08, 0.46, 0.58, TEX_SHINGLES, 0.88, 0.86)
				cote_cap.position = Vector3(0.0, 5.46, 0.0)
				beg.add_child(cote_cap)

			_:
				var is_timber: bool = tname in ["city_tavern_6a.png", "city_bakery_5a.png", "city_cottage_4c.png", "city_house_4b.png"]
				var is_slate: bool = tname in ["city_guild_7b.png", "city_manor_7a.png", "building_ropewalk.png"]
				var wall_t: String = TEX_PLASTER if tname == "city_cottage_4c.png" else TEX_BRICK
				var roof_t: String = TEX_SLATE_ROOF if is_slate else TEX_CLAY_ROOF
				var wh: float = 2.40 if tname in ["city_guild_7b.png", "city_manor_7a.png", "city_garrison_7c.png"] else 1.95
				var rh: float = 1.28 if wh > 2.2 else 1.04
				_build_stepped_gable(root, r, wh, rh, wall_t, roof_t, is_timber, Color(0.96, 0.72, 0.34), tname)


static func _build_landmarks_and_props(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	# 1. Grote Markt Sculpted 3D Limestone Fountain
	var fpos: Vector2 = BrugesCityMapDataScript.FOUNTAIN_POS
	var f_basin := HD2DLib.make_textured_cylinder(1.02, 1.08, 0.44, TEX_LIMESTONE, 0.80, 0.88)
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

	var f_shaft := HD2DLib.make_textured_cylinder(0.22, 0.30, 0.68, TEX_LIMESTONE, 0.78, 0.88)
	f_shaft.position = to_3d(fpos, 0.62)
	root.add_child(f_shaft)
	var f_bowl := HD2DLib.make_textured_cylinder(0.46, 0.20, 0.18, TEX_LIMESTONE, 0.80, 0.88)
	f_bowl.position = to_3d(fpos, 0.98)
	root.add_child(f_bowl)
	var f_finial := HD2DLib.make_textured_cylinder(0.07, 0.14, 0.36, TEX_LIMESTONE, 0.80, 0.88)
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
	var oven_base := HD2DLib.make_textured_box(Vector3(1.10, 0.74, 0.92), TEX_LIMESTONE, 0.85, 0.90)
	oven_base.position = to_3d(oven_pos, 0.37)
	root.add_child(oven_base)
	var oven_dome := HD2DLib.make_textured_cylinder(0.34, 0.48, 0.64, TEX_BRICK, 0.85, 0.88)
	oven_dome.position = to_3d(oven_pos, 1.02)
	root.add_child(oven_dome)
	var oven_frame := HD2DLib.make_textured_box(Vector3(0.42, 0.36, 0.06), TEX_IRON, 1.4, 0.56)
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


static func _emit_quad_out(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	n_hint: Vector3
) -> void:
	var n: Vector3 = (p2 - p0).cross(p1 - p0)
	if n.length_squared() < 0.000001:
		n = n_hint
	n = n.normalized()
	if n.dot(n_hint) < 0.0:
		n = -n
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv3); st.add_vertex(p3)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
	else:
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv3); st.add_vertex(p3)


static func _append_mesh_uv_norm(st: SurfaceTool, src: ArrayMesh, xf: Transform3D) -> void:
	var arrays: Array = src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n_mat: Basis = xf.basis.inverse().transposed()
	for idx: int in indices:
		st.set_normal((n_mat * norms[idx]).normalized())
		st.set_uv(uvs[idx])
		st.add_vertex(xf * verts[idx])


static func _ensure_praam_meshes() -> void:
	if _praam_hull_mesh != null:
		return

	# Canonical sculpted Flemish *praam* canal barge (beam ~1.92m, length ~3.36m, oriented along Z).
	# Flared clinker sides, upturned raked bow & stern prows, hollow gunwale coaming, mooring bitts & stern tiller.
	var st_hull := SurfaceTool.new()
	st_hull.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 4 longitudinal cross-sections: [z, bot_hw, top_hw, bot_y, top_y]
	var stations: Array = [
		[-1.68, 0.40, 0.56, 0.22, 0.56],  # Raked upturned stern prow
		[-1.02, 0.72, 0.94, 0.00, 0.44],  # Aft shoulder
		[ 1.02, 0.72, 0.94, 0.00, 0.44],  # Bow shoulder
		[ 1.68, 0.38, 0.54, 0.24, 0.58],  # Raked upturned bow prow
	]
	var uv_s := 0.85
	var rim_w := 0.11
	var inner_y := 0.30

	for si in range(stations.size() - 1):
		var a: Array = stations[si]
		var b: Array = stations[si + 1]
		var za: float = float(a[0]); var bwa: float = float(a[1]); var twa: float = float(a[2]); var bya: float = float(a[3]); var tya: float = float(a[4])
		var zb: float = float(b[0]); var bwb: float = float(b[1]); var twb: float = float(b[2]); var byb: float = float(b[3]); var tyb: float = float(b[4])
		var seg_l: float = absf(zb - za) * uv_s
		var u0: float = (za + 1.68) * uv_s
		var u1: float = (zb + 1.68) * uv_s

		# Starboard (+X) & Port (-X) outer flared hull planks
		_emit_quad_out(st_hull,
			Vector3(twa, tya, za), Vector3(twb, tyb, zb), Vector3(bwb, byb, zb), Vector3(bwa, bya, za),
			Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.48), Vector2(u0, 0.48), Vector3(1.0, -0.25, 0.0))
		_emit_quad_out(st_hull,
			Vector3(-twb, tyb, zb), Vector3(-twa, tya, za), Vector3(-bwa, bya, za), Vector3(-bwb, byb, zb),
			Vector2(u1, 0.0), Vector2(u0, 0.0), Vector2(u0, 0.48), Vector2(u1, 0.48), Vector3(-1.0, -0.25, 0.0))

		# Gunwale top cap rail (Starboard & Port)
		var itwa: float = maxf(0.18, twa - rim_w)
		var itwb: float = maxf(0.18, twb - rim_w)
		_emit_quad_out(st_hull,
			Vector3(itwa, tya, za), Vector3(itwb, tyb, zb), Vector3(twb, tyb, zb), Vector3(twa, tya, za),
			Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.14), Vector2(u0, 0.14), Vector3.UP)
		_emit_quad_out(st_hull,
			Vector3(-twa, tya, za), Vector3(-twb, tyb, zb), Vector3(-itwb, tyb, zb), Vector3(-itwa, tya, za),
			Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.14), Vector2(u0, 0.14), Vector3.UP)

		# Inner coaming walls dropping from gunwale down to deck
		var dya: float = minf(tya - 0.05, inner_y)
		var dyb: float = minf(tyb - 0.05, inner_y)
		_emit_quad_out(st_hull,
			Vector3(itwb, tyb, zb), Vector3(itwa, tya, za), Vector3(itwa, dya, za), Vector3(itwb, dyb, zb),
			Vector2(u1, 0.0), Vector2(u0, 0.0), Vector2(u0, 0.24), Vector2(u1, 0.24), Vector3(-1.0, 0.15, 0.0))
		_emit_quad_out(st_hull,
			Vector3(-itwa, tya, za), Vector3(-itwb, tyb, zb), Vector3(-itwb, dyb, zb), Vector3(-itwa, dya, za),
			Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.24), Vector2(u0, 0.24), Vector3(1.0, 0.15, 0.0))

		# Raked bottom hull underside
		_emit_quad_out(st_hull,
			Vector3(-bwa, bya, za), Vector3(bwa, bya, za), Vector3(bwb, byb, zb), Vector3(-bwb, byb, zb),
			Vector2(0.0, 0.0), Vector2(1.2, 0.0), Vector2(1.2, seg_l), Vector2(0.0, seg_l), Vector3.DOWN)

	# Stern (-Z) & Bow (+Z) raked transom plates + top rail caps
	var s0: Array = stations[0]
	var s3: Array = stations[3]
	_emit_quad_out(st_hull,
		Vector3(-float(s0[2]), float(s0[4]), float(s0[0])), Vector3(float(s0[2]), float(s0[4]), float(s0[0])),
		Vector3(float(s0[1]), float(s0[3]), float(s0[0])), Vector3(-float(s0[1]), float(s0[3]), float(s0[0])),
		Vector2(0.0, 0.0), Vector2(0.9, 0.0), Vector2(0.8, 0.35), Vector2(0.1, 0.35), Vector3(0.0, -0.3, -1.0))
	_emit_quad_out(st_hull,
		Vector3(float(s3[2]), float(s3[4]), float(s3[0])), Vector3(-float(s3[2]), float(s3[4]), float(s3[0])),
		Vector3(-float(s3[1]), float(s3[3]), float(s3[0])), Vector3(float(s3[1]), float(s3[3]), float(s3[0])),
		Vector2(0.0, 0.0), Vector2(0.9, 0.0), Vector2(0.8, 0.35), Vector2(0.1, 0.35), Vector3(0.0, -0.3, 1.0))

	# Proud gunwale rub-rails, bow/stern oak mooring bitts, and curved stern rudder tiller
	for sx: float in [-0.96, 0.96]:
		_append_mesh_uv_norm(st_hull, MeshBatcher.make_uv_box_mesh(Vector3(0.07, 0.08, 2.02), 0.90), Transform3D(Basis.IDENTITY, Vector3(sx, 0.42, 0.0)))
	_append_mesh_uv_norm(st_hull, MeshBatcher.make_uv_box_mesh(Vector3(0.14, 0.28, 0.14), 0.90), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, 1.48)))
	_append_mesh_uv_norm(st_hull, MeshBatcher.make_uv_box_mesh(Vector3(0.12, 0.24, 0.12), 0.90), Transform3D(Basis.IDENTITY, Vector3(-0.34, 0.60, -1.42)))
	_append_mesh_uv_norm(st_hull, MeshBatcher.make_uv_box_mesh(Vector3(0.09, 0.10, 0.72), 0.90), Transform3D(Basis(Vector3.RIGHT, -0.14), Vector3(0.08, 0.64, -1.36)))
	_append_mesh_uv_norm(st_hull, MeshBatcher.make_uv_box_mesh(Vector3(0.08, 0.36, 0.22), 0.90), Transform3D(Basis.IDENTITY, Vector3(0.08, 0.36, -1.72)))
	st_hull.generate_tangents()
	st_hull.index()
	_praam_hull_mesh = st_hull.commit()

	# Recessed weathered oak deck planks, fore/aft raised decked prows, and 3 transverse thwarts
	var st_deck := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_deck.append_from(MeshBatcher.make_uv_box_mesh(Vector3(1.56, 0.08, 2.20), 0.84), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.29, 0.0)))
	st_deck.append_from(MeshBatcher.make_uv_box_mesh(Vector3(1.16, 0.08, 0.56), 0.86), 0, Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.0, 0.44, 1.32)))
	st_deck.append_from(MeshBatcher.make_uv_box_mesh(Vector3(1.20, 0.08, 0.54), 0.86), 0, Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, 0.43, -1.32)))
	for tz: float in [-0.78, 0.0, 0.78]:
		st_deck.append_from(MeshBatcher.make_uv_box_mesh(Vector3(1.60, 0.06, 0.18), 0.88), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, tz)))
	_praam_deck_mesh = st_deck.commit()

	# Batched merchant canal cargo: plump burlap sacks, hooped oak casks & woven-canvas tarped bale
	var st_bur := SurfaceTool.new()
	st_bur.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bur.append_from(MeshBatcher.make_uv_cylinder_mesh(0.16, 0.22, 0.42, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(0.14, 0.2, -0.10)), Vector3(0.32, 0.52, -0.34)))
	st_bur.append_from(MeshBatcher.make_uv_cylinder_mesh(0.15, 0.21, 0.40, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(-0.12, -0.3, 0.14)), Vector3(0.36, 0.50, 0.08)))
	st_bur.append_from(MeshBatcher.make_uv_cylinder_mesh(0.14, 0.19, 0.38, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(0.18, 0.4, 0.22)), Vector3(0.24, 0.74, -0.14)))
	_praam_cargo_burlap_mesh = st_bur.commit()

	var st_oak := SurfaceTool.new()
	st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_oak.append_from(MeshBatcher.make_uv_cylinder_mesh(0.20, 0.23, 0.52, 0.96, 10), 0, Transform3D(Basis.IDENTITY, Vector3(-0.34, 0.58, -0.44)))
	st_oak.append_from(MeshBatcher.make_uv_cylinder_mesh(0.19, 0.21, 0.50, 0.96, 10), 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.28, 0.52, -0.02)))
	_praam_cargo_oak_mesh = st_oak.commit()

	var st_ir := SurfaceTool.new()
	st_ir.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hy: float in [0.46, 0.70]:
		st_ir.append_from(MeshBatcher.make_uv_cylinder_mesh(0.228, 0.228, 0.04, 1.4, 10), 0, Transform3D(Basis.IDENTITY, Vector3(-0.34, hy, -0.44)))
	for hx: float in [-0.42, -0.14]:
		st_ir.append_from(MeshBatcher.make_uv_cylinder_mesh(0.212, 0.212, 0.04, 1.4, 10), 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(hx, 0.52, -0.02)))
	_praam_cargo_iron_mesh = st_ir.commit()

	var st_cv := SurfaceTool.new()
	st_cv.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Domed canvas-tarped merchant parcel forward of midship
	st_cv.append_from(MeshBatcher.make_uv_box_mesh(Vector3(0.96, 0.34, 0.64), 0.95), 0, Transform3D(Basis.IDENTITY, Vector3(-0.04, 0.50, 0.54)))
	st_cv.append_from(MeshBatcher.make_uv_cylinder_mesh(0.26, 0.30, 0.94, 0.95, 8), 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.04, 0.64, 0.54)))
	_praam_cargo_canvas_mesh = st_cv.commit()


static func _build_canal_barges(root: Node3D, handles: Dictionary) -> void:
	_ensure_praam_meshes()
	var hull_mat := HD2DLib.make_surface_material(TEX_TIMBER, 0.85, 0.88, Color(0.82, 0.72, 0.60), false)
	var deck_mat := HD2DLib.make_surface_material(TEX_OAK, 0.84, 0.86, Color(0.86, 0.76, 0.62), false)
	var burlap_mat := HD2DLib.make_surface_material(TEX_BURLAP, 1.30, 0.92, Color(0.84, 0.76, 0.62), false)
	var cask_mat := HD2DLib.make_surface_material(TEX_OAK, 0.96, 0.84, Color(0.76, 0.58, 0.38), false)
	var iron_mat := HD2DLib.make_surface_material(TEX_IRON, 1.40, 0.52, Color.WHITE, false)
	var canvas_mat := HD2DLib.make_surface_material(TEX_CANVAS, 0.95, 0.90, Color(0.74, 0.66, 0.54), false)

	var barge_nodes: Array[Node3D] = []
	for bt: Dictionary in BrugesCityMapDataScript.get_canal_boats():
		var r: Rect2 = bt["rect"]
		var is_horiz: bool = bool(bt.get("horiz", r.size.x > r.size.y))
		var has_cargo: bool = bool(bt.get("cargo", false))

		var b_node := Node3D.new()
		b_node.position = to_3d(r.get_center(), WATER_Y + 0.08)
		b_node.rotation.y = PI * 0.5 if is_horiz else 0.0
		root.add_child(b_node)

		var hull := MeshInstance3D.new()
		hull.mesh = _praam_hull_mesh
		hull.material_override = hull_mat
		b_node.add_child(hull)

		var deck := MeshInstance3D.new()
		deck.mesh = _praam_deck_mesh
		deck.material_override = deck_mat
		b_node.add_child(deck)

		if has_cargo:
			var bur_mi := MeshInstance3D.new()
			bur_mi.mesh = _praam_cargo_burlap_mesh
			bur_mi.material_override = burlap_mat
			b_node.add_child(bur_mi)

			var oak_mi := MeshInstance3D.new()
			oak_mi.mesh = _praam_cargo_oak_mesh
			oak_mi.material_override = cask_mat
			b_node.add_child(oak_mi)

			var ir_mi := MeshInstance3D.new()
			ir_mi.mesh = _praam_cargo_iron_mesh
			ir_mi.material_override = iron_mat
			ir_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_node.add_child(ir_mi)

			var cv_mi := MeshInstance3D.new()
			cv_mi.mesh = _praam_cargo_canvas_mesh
			cv_mi.material_override = canvas_mat
			b_node.add_child(cv_mi)

		barge_nodes.append(b_node)
	handles["barge_nodes"] = barge_nodes
