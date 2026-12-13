extends RefCounted

## Procedural 3D diorama builder for Port of Bruges (`bruges`).
## Converts the 1600x1040 Flemish harbor into a multi-level Octopath-style HD-2D
## miniature with stepped-gable brick guildhalls, Zwin sea water, dockside wharf,
## merchant cog *De Zwaan*, outdoor bakery oven, and Flemish harbor ramparts.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const ShipBuilder := preload("res://scripts/hd2d/HD2DShipBuilder.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(800.0, 520.0)
const WATER_Y := -0.78
const DECK_Y := WATER_Y + 1.04

const TEX_COBBLES := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_CLAY_ROOF := "res://assets/hd2d/textures/tex_clay_roof.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_SAIL := "res://assets/hd2d/textures/tex_sail_canvas.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"


static func ground_y_at(p2d: Vector2) -> float:
	if p2d.x < 224.0:
		return WATER_Y
	if p2d.x < 256.0:
		return 0.045
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = bool(root.get_meta("open_world_chunk", false))
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.20, 0.34, 0.54),
			Color(0.56, 0.60, 0.68),
			Color(0.40, 0.44, 0.50),
			0.98,
			Color(1.0, 0.92, 0.80),
			0.0026
		)

	_build_ground_and_water(root, handles, is_ow)
	_build_harbor_architecture(root, assets_ref, handles)
	_build_merchant_cog(root, region_ref, handles)
	_build_harbor_props_and_foliage(root, region_ref, assets_ref, handles)
	return handles


static func _add_ground_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material() -> ShaderMaterial:
	var splat_rect := Rect2(200.0, -200.0, 1600.0, 1440.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 160)

	# Ch 1 (G): Organic coastal countryside mottling outside the harbor plaza
	sc.paint_mottle(1, 0.62, 0.0055, 0.49, 601)

	# Ch 2 (B): Heavy harbor cobbles over main port plaza, erased cleanly for lawns
	sc.paint_rect(Rect2(256, 0, 1344, 1040), 2, 1.0, 22.0, 14.0)
	sc.erase_rect(Rect2(928, 24, 640, 328), 2, 42.0, 28.0)
	sc.erase_rect(Rect2(1088, 608, 480, 384), 2, 42.0, 28.0)
	sc.erase_rect(Rect2(256, 0, 1344, 1040), 1, 20.0, 10.0)

	# Ch 0 (R): Ropewalk & cottage dirt paths + soft transition verges along harbor lawns
	for dr: Rect2 in [
		Rect2(880, 215, 620, 78),
		Rect2(1068, 535, 360, 88),
		Rect2(1262, 836, 98, 130),
	]:
		sc.erase_rect(dr, 2, 28.0, 18.0)
		sc.paint_rect(dr, 0, 1.0, 40.0, 24.0)
	sc.paint_rect(Rect2(928, 24, 640, 328).grow(12.0), 0, 0.42, 34.0, 24.0)
	sc.paint_rect(Rect2(1088, 608, 480, 384).grow(12.0), 0, 0.42, 34.0, 24.0)

	# Ch 3 (A): North Gate Flemish cobble avenue
	var cobble_strip := Rect2(660, 0, 120, 276)
	sc.erase_rect(cobble_strip, 2, 18.0, 12.0)
	sc.erase_rect(cobble_strip, 0, 18.0, 12.0)
	sc.paint_rect(cobble_strip, 3, 1.0, 22.0, 14.0)

	return TerrainSplat.create_material(sc.build_texture(false), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_PINE_NEEDLES,
		"tex_b": TEX_COBBLES,
		"tex_a": TEX_FLEMISH_COBBLE,
		"tint_base": Color(0.88, 0.94, 0.84),
		"tint_r": Color(0.95, 0.90, 0.84),
		"tint_g": Color(0.84, 0.90, 0.80),
		"tint_b": Color.WHITE,
		"tint_a": Color(1.04, 1.00, 0.94),
		"uv_base": 0.50,
		"uv_r": 0.58,
		"uv_g": 0.46,
		"uv_b": 0.58,
		"uv_a": 0.62,
		"side_layer": 3,
		"wet_layer": 0,
		"wobble_world_m": 0.52,
		"edge_noise_amp": 0.34,
		"blend_sharpness": 0.44,
		"fusion_softness": 0.54,
		"seam_tint_amp": 0.14,
		"dist_anti_moire": 0.70,
		"macro_var_amp": 0.12,
	})


static func _build_ground_and_water(root: Node3D, _handles: Dictionary, is_ow: bool = false) -> void:
	# Zwin estuary seabed + sea channel (clamped strictly to [0..1600, 0..1040] in open-world mode)
	var sea_rect := Rect2(0, 0, 256, 1040) if is_ow else Rect2(-2400, -1400, 2660, 3840)
	_add_ground_slab(root, sea_rect, -1.62, 0.40, TEX_PEAT, 0.45, Color(0.32, 0.40, 0.46))
	var water := HD2DLib.make_water_plane(Vector2(sea_rect.size.x / PX_PER_M, sea_rect.size.y / PX_PER_M), Color(0.04, 0.14, 0.22), Color(0.11, 0.28, 0.40), Color(0.36, 0.62, 0.72))
	water.position = to_3d(sea_rect.get_center(), WATER_Y)
	root.add_child(water)

	var splat_mat := _build_splat_material()

	# Surrounding coastal Flanders countryside beyond harbor ramparts (standalone only)
	var splat_slabs: Array[MeshInstance3D] = []
	if not is_ow:
		for mr: Rect2 in [
			Rect2(256, -1400, 3400, 1400),
			Rect2(1600, 0, 2056, 2440),
			Rect2(256, 1040, 1344, 1400),
		]:
			var m_slab := _add_ground_slab(root, mr, 0.0, 1.65, TEX_MOSS, 0.48, Color(0.84, 0.90, 0.80))
			m_slab.material_override = splat_mat
			m_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			splat_slabs.append(m_slab)

	# Splat-blended harbor plaza + stone quay wall
	var plaza_slab := _add_ground_slab(root, Rect2(256, 0, 1344, 1040), 0.0, 1.85, TEX_COBBLES, 0.58)
	plaza_slab.material_override = splat_mat
	plaza_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splat_slabs.append(plaza_slab)
	MeshBatcher.merge_shared_shader_meshes(root, splat_slabs, splat_mat, "PortTerrainSplatMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	_add_ground_slab(root, Rect2(228, 0, 28, 1040), 0.01, 1.80, TEX_STONE, 0.62, Color(0.84, 0.84, 0.88))

	# Weathered oak wharf deck along the quay edge + sunken oak pilings
	_add_ground_slab(root, Rect2(222, 0, 34, 1040), 0.045, 0.22, TEX_OAK, 0.65)
	for py in range(28, 1020, 72):
		var piling := HD2DLib.make_textured_cylinder(0.13, 0.15, 1.85, TEX_TIMBER, 0.75, 0.90)
		piling.position = to_3d(Vector2(223.0, float(py)), -0.68)
		root.add_child(piling)

	# 3D treeline perimeter ridges + coastal sea spray along the Zwin quay (no 2D horizon sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 42.0, 36.0, Color(0.12, 0.18, 0.22))
	var spray := HD2DLib.make_sea_spray_particles(Vector3(1.2, 0.6, 12.0), 22)
	spray.position = to_3d(Vector2(215.0, 480.0), WATER_Y + 0.45)
	root.add_child(spray)


static func _build_stepped_gable_building(
	parent: Node3D,
	rect: Rect2,
	wall_h: float,
	roof_h: float,
	wall_tex: String,
	roof_tex: String,
	is_half_timber_upper: bool = false,
	_add_chimney: bool = true,
	window_emissive: Color = Color(0.96, 0.72, 0.30),
	tex_name: String = ""
) -> Node3D:
	return BuildingComposer.build(
		parent,
		to_3d(rect.get_center(), 0.0),
		rect.size.x / PX_PER_M,
		wall_h,
		roof_h,
		rect.size.y / PX_PER_M,
		tex_name,
		wall_tex,
		roof_tex,
		is_half_timber_upper,
		window_emissive
	)


static func _build_harbor_architecture(root: Node3D, assets_ref, handles: Dictionary) -> void:
	# 1. Port Warehouse aligned to 2D collider (364, 112, 288, 122)
	_build_stepped_gable_building(root, Rect2(364, 112, 288, 122), 2.65, 1.45, TEX_BRICK, TEX_SLATE_ROOF, false, false, Color(0.96, 0.72, 0.32), "building_warehouse.png")

	# 2. Clara's Ropewalk aligned to 2D collider (950, 96, 456, 102)
	_build_stepped_gable_building(root, Rect2(950, 96, 456, 102), 2.25, 1.28, TEX_TIMBER, TEX_SLATE_ROOF, true, false, Color(0.96, 0.72, 0.32), "building_ropewalk.png")

	# 3. Baker Pieter's Shop aligned to collider (722, 536, 148, 72) + Outdoor Domed Bread Oven (876, 550, 56, 46)
	_build_stepped_gable_building(root, Rect2(722, 536, 148, 72), 2.05, 1.25, TEX_PLASTER, TEX_CLAY_ROOF, true, true, Color(0.98, 0.66, 0.24), "building_baker.png")

	var oven_rect := Rect2(876, 550, 56, 46)
	var oven_base := HD2DLib.make_textured_box(Vector3(1.15, 0.78, 0.96), TEX_STONE, 0.85, 0.90)
	oven_base.position = to_3d(oven_rect.get_center(), 0.39)
	root.add_child(oven_base)
	var oven_dome := HD2DLib.make_textured_cylinder(0.36, 0.52, 0.68, TEX_BRICK, 0.85, 0.88)
	oven_dome.position = to_3d(oven_rect.get_center(), 1.05)
	root.add_child(oven_dome)
	var oven_frame := HD2DLib.make_color_box(Vector3(0.44, 0.38, 0.06), Color(0.14, 0.11, 0.10), 0.92)
	oven_frame.position = to_3d(oven_rect.get_center(), 0.44) + Vector3(0.0, 0.0, 0.48)
	root.add_child(oven_frame)
	var oven_embers_inset := HD2DLib.make_color_box(Vector3(0.32, 0.24, 0.04), Color(0.95, 0.38, 0.08), 0.35, Color(1.0, 0.46, 0.12), 2.5)
	oven_embers_inset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	oven_embers_inset.position = to_3d(oven_rect.get_center(), 0.42) + Vector3(0.0, 0.0, 0.50)
	root.add_child(oven_embers_inset)
	handles["oven_glow_pos"] = to_3d(oven_rect.get_center(), 0.56) + Vector3(0.0, 0.0, 0.72)
	var oven_embers := HD2DLib.make_ember_particles(Vector3(0.24, 0.14, 0.24), 18)
	oven_embers.position = to_3d(oven_rect.get_center(), 1.45)
	root.add_child(oven_embers)

	# 4. Uncle Willem's Cottage aligned to 2D collider (1216, 756, 192, 92)
	_build_stepped_gable_building(root, Rect2(1216, 756, 192, 92), 2.35, 1.38, TEX_PLASTER, TEX_CLAY_ROOF, true, true, Color(0.98, 0.74, 0.34), "building_house.png")
	handles["willem_door_pos"] = to_3d(Vector2(1312, 856), 1.45)

	# 5. Northern Flemish Harbor Ramparts & Gatehouses (North Gate x=720, NE Towpath x=1526)
	var wall_spans: Array = [
		Rect2(256, 0, 412, 34),
		Rect2(772, 0, 178, 34),
		Rect2(1406, 0, 74, 34),
		Rect2(1570, 0, 62, 34),
	]
	for wr: Rect2 in wall_spans:
		var wm := HD2DLib.make_textured_box(Vector3(wr.size.x / PX_PER_M, 2.25, wr.size.y / PX_PER_M), TEX_BRICK, 0.65, 0.88)
		wm.position = to_3d(wr.get_center(), 1.125)
		root.add_child(wm)

	for gx: float in [720.0, 1526.0]:
		for side: float in [-1.25, 1.25]:
			var tower := HD2DLib.make_textured_box(Vector3(0.86, 2.85, 0.86), TEX_BRICK, 0.72, 0.88)
			tower.position = to_3d(Vector2(gx, 28.0), 1.425) + Vector3(side, 0.0, 0.0)
			root.add_child(tower)
			var cap := HD2DLib.make_textured_box(Vector3(0.96, 0.55, 0.96), TEX_SLATE_ROOF, 0.75, 0.85)
			cap.position = tower.position + Vector3(0.0, 1.68, 0.0)
			root.add_child(cap)
		var arch_bridge := HD2DLib.make_textured_box(Vector3(2.35, 0.85, 0.84), TEX_BRICK, 0.72, 0.88)
		arch_bridge.position = to_3d(Vector2(gx, 28.0), 2.42)
		root.add_child(arch_bridge)
		var arch_cap := HD2DLib.make_textured_box(Vector3(2.55, 0.42, 0.96), TEX_SLATE_ROOF, 0.75, 0.85)
		arch_cap.position = to_3d(Vector2(gx, 28.0), 3.00)
		root.add_child(arch_cap)
		var keystone := HD2DLib.make_textured_box(Vector3(0.42, 0.34, 0.92), TEX_STONE, 0.80, 0.90)
		keystone.position = to_3d(Vector2(gx, 28.0), 2.08)
		root.add_child(keystone)
		for bi in [-0.46, 0.0, 0.46]:
			var bar := HD2DLib.make_color_box(Vector3(0.06, 0.36, 0.06), Color(0.18, 0.19, 0.22), 0.55, Color.BLACK, 0.0, 0.55)
			bar.position = to_3d(Vector2(gx, 28.0), 1.84) + Vector3(bi, 0.0, 0.0)
			root.add_child(bar)


static func _build_merchant_cog(root: Node3D, region_ref, handles: Dictionary) -> void:
	ShipBuilder.build_merchant_cog(
		root,
		region_ref,
		handles,
		PX_PER_M,
		WATER_Y,
		func(p2d: Vector2, y_val: float) -> Vector3: return to_3d(p2d, y_val)
	)


static func _build_harbor_props_and_foliage(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	# Church Inquisitor's Wooden Pulpit (744, 290, 112, 64)
	var pulpit_base := HD2DLib.make_textured_box(Vector3(2.30, 0.64, 1.32), TEX_TIMBER, 0.75, 0.86)
	pulpit_base.position = to_3d(Vector2(800, 322), 0.32)
	root.add_child(pulpit_base)
	var pulpit_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_church_pulpit.png"), "prop_church_pulpit.png", 0.050)
	pulpit_spr.position = to_3d(Vector2(800, 318), 0.64)
	root.add_child(pulpit_spr)

	# Fixed Bruges landmarks (Rigging post, Noticeboard, Milestone, Flour sacks, Barrels)
	var fixed_props: Array = [
		{"tex": "prop_rigging_post.png", "pos": region_ref.HARBOUR_RIGGING_POST if region_ref != null else Vector2(1018, 286), "ps": 0.052},
		{"tex": "prop_noticeboard.png", "pos": region_ref.NOTICEBOARD_POS if region_ref != null else Vector2(462, 312), "ps": 0.050},
		{"tex": "prop_milestone.png", "pos": Vector2(1463, 258), "ps": 0.052},
		{"tex": "prop_rope_windlass.png", "pos": Vector2(1110, 224), "ps": 0.050},
		{"tex": "prop_flour_sack_stack.png", "pos": Vector2(746, 616), "ps": 0.046},
		{"tex": "prop_flour_sack_stack.png", "pos": Vector2(852, 616), "ps": 0.046},
		{"tex": "prop_barrel.png", "pos": Vector2(396, 250), "ps": 0.048},
		{"tex": "prop_barrel.png", "pos": Vector2(422, 260), "ps": 0.048},
		{"tex": "prop_crate.png", "pos": Vector2(612, 248), "ps": 0.048},
		{"tex": "prop_stall_food.png", "pos": Vector2(656, 608), "ps": 0.052},
		{"tex": "prop_stall_gear.png", "pos": Vector2(968, 262), "ps": 0.052},
	]
	for fp: Dictionary in fixed_props:
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex(fp["tex"]), fp["tex"], float(fp["ps"]))
		var p2: Vector2 = fp["pos"]
		pspr.position = to_3d(p2, ground_y_at(p2))
		root.add_child(pspr)

	# Wharf iron bollards
	var bollards: Array = region_ref.WHARF_BOLLARDS if region_ref != null else [Vector2(246, 300), Vector2(246, 510), Vector2(246, 720)]
	for bp in bollards:
		var bp2 := Vector2(bp)
		var b_post := HD2DLib.make_textured_cylinder(0.11, 0.14, 0.56, TEX_TIMBER, 0.85, 0.88)
		b_post.position = to_3d(bp2, ground_y_at(bp2) + 0.28)
		root.add_child(b_post)

	# Toggleable quest props: Twine cache, Drifted harbor crate, Bobbing shuttle pouch
	var twine_p: Vector2 = region_ref.TWINE_CACHE_POS if region_ref != null else Vector2(624, 654)
	var twine_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_twine_cache.png"), "prop_twine_cache.png", 0.050)
	twine_spr.position = to_3d(twine_p, ground_y_at(twine_p))
	root.add_child(twine_spr)
	handles["twine_cache"] = twine_spr

	var crate_p: Vector2 = region_ref.DRIFTED_CRATE_POS if region_ref != null else Vector2(142, 742)
	var drifted_crate := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crate.png"), "prop_crate.png", 0.050)
	drifted_crate.position = to_3d(crate_p, WATER_Y + 0.05)
	root.add_child(drifted_crate)
	handles["drifted_crate"] = drifted_crate

	var pouch_p: Vector2 = region_ref.BOBBING_POUCH_POS if region_ref != null else Vector2(168, 224)
	var pouch_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shuttle_pouch.png"), "prop_shuttle_pouch.png", 0.048)
	pouch_spr.position = to_3d(pouch_p, WATER_Y + 0.06)
	root.add_child(pouch_spr)
	handles["bobbing_pouch"] = pouch_spr

	# Lime & oak trees around Ropewalk lawn & Uncle Willem's cottage garden
	var tree_spots: Array[Vector2] = [
		Vector2(986, 206), Vector2(1438, 188), Vector2(1514, 294),
		Vector2(1178, 728), Vector2(1468, 694), Vector2(1506, 876), Vector2(1148, 922),
	]
	for tp: Vector2 in tree_spots:
		var ts := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_lime_tree.png"), "prop_lime_tree.png", 0.064)
		ts.position = to_3d(tp, ground_y_at(tp))
		root.add_child(ts)

	# Bruges iron lantern posts -> bulb visuals + candidate specs for 6-slot light pooler
	var lantern_pts: Array[Vector2] = [
		Vector2(278, 286), Vector2(278, 520), Vector2(278, 760),
		Vector2(548, 266), Vector2(686, 128), Vector2(772, 128),
		Vector2(972, 224), Vector2(1248, 224), Vector2(736, 560),
		Vector2(868, 560), Vector2(1264, 868), Vector2(1476, 136),
	]
	var lspecs: Array = []
	for li in range(lantern_pts.size()):
		var lp: Vector2 = lantern_pts[li]
		var gy_l := ground_y_at(lp)
		var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_lantern.png"), "prop_lantern.png", 0.048, true, 0.22)
		lspr.position = to_3d(lp, gy_l)
		root.add_child(lspr)
		var flame_y := gy_l + 17.0 * 0.048
		var bulb := HD2DLib.make_soft_glow_halo(to_3d(lp, flame_y), 0.44, Color(1.0, 0.76, 0.34), 0.26)
		root.add_child(bulb)
		lspecs.append({
			"pos": to_3d(lp, flame_y + 0.06),
			"bulb": bulb,
			"color": Color(1.0, 0.78, 0.38),
			"energy": 2.45,
			"range": 8.6,
			"attenuation": 1.55,
			"flicker_phase": float(li) * 1.15,
			"flicker_amp": 0.07,
		})
	handles["lantern_specs"] = lspecs

	# Wake foam ribbon quads trailing behind De Zwaan across the Zwin channel
	var wake_ribbons: Array = []
	for wi in range(10):
		var qm := PlaneMesh.new()
		qm.size = Vector2(0.76, 0.44)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wmat := StandardMaterial3D.new()
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.albedo_color = Color(0.84, 0.94, 0.98, 0.58)
		mi.material_override = wmat
		mi.visible = false
		root.add_child(mi)
		wake_ribbons.append({"mesh": mi, "mat": wmat, "idx": wi})
	handles["ship_wake_ribbons"] = wake_ribbons

	# Articulated flapping sea gulls wheeling over the Zwin quay & rooftops
	var gulls: Array = []
	var gull_body_mat := StandardMaterial3D.new()
	gull_body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gull_body_mat.albedo_color = Color(0.92, 0.94, 0.97)
	var wing_mat := StandardMaterial3D.new()
	wing_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing_mat.albedo_color = Color(0.82, 0.86, 0.92)
	for gi in range(6):
		var g_root := Node3D.new()
		g_root.name = "HarborGull_%d" % gi
		var body_mi := MeshInstance3D.new()
		var body_box := BoxMesh.new()
		body_box.size = Vector3(0.11, 0.06, 0.34)
		body_mi.mesh = body_box
		body_mi.material_override = gull_body_mat
		body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_root.add_child(body_mi)

		var l_hinge := Node3D.new()
		l_hinge.position = Vector3(-0.04, 0.01, 0.0)
		var l_wing := MeshInstance3D.new()
		var w_box := BoxMesh.new()
		w_box.size = Vector3(0.42, 0.025, 0.14)
		l_wing.mesh = w_box
		l_wing.position = Vector3(-0.21, 0.0, 0.0)
		l_wing.material_override = wing_mat
		l_wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_hinge.add_child(l_wing)
		g_root.add_child(l_hinge)

		var r_hinge := Node3D.new()
		r_hinge.position = Vector3(0.04, 0.01, 0.0)
		var r_wing := MeshInstance3D.new()
		r_wing.mesh = w_box
		r_wing.position = Vector3(0.21, 0.0, 0.0)
		r_wing.material_override = wing_mat
		r_wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r_hinge.add_child(r_wing)
		g_root.add_child(r_hinge)

		root.add_child(g_root)
		gulls.append({
			"root": g_root,
			"lw": l_hinge,
			"rw": r_hinge,
			"center": to_3d(Vector2(210.0 + float(gi % 3) * 185.0, 250.0 + float(gi / 3) * 340.0), 0.0),
			"rx": 2.8 + float(gi % 3) * 1.1,
			"rz": 2.2 + float((gi + 1) % 3) * 0.95,
			"spd": 0.42 + float(gi % 4) * 0.09,
			"phase": float(gi) * 1.18,
			"base_y": 6.4 + float(gi % 3) * 1.15,
		})
	handles["harbor_gulls"] = gulls
