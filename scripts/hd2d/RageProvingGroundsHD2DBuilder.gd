extends RefCounted

## Octopath-style 3D diorama builder for the RAGE Proving Grounds (`rage_proving_grounds`).
## Features a stone Reien canal, low-parapet cobble bridge for Euphoria ledge-hangs,
## wide cobble drift loops, Flemish guildhall backdrop, weather bell-post, and lanterns.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")

const PX_PER_M := 48.0
const ORIGIN_2D := Vector2(960.0, 640.0)
const WATER_Y := -0.78

const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_HARBOR_COBBLE := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_CLAY_ROOF := "res://assets/hd2d/textures/tex_clay_roof.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"


static func ground_y_at(p2d: Vector2) -> float:
	if Rect2(860, 560, 200, 120).has_point(p2d):
		return 0.12
	if (p2d.x >= 880.0 and p2d.x <= 1040.0) and (p2d.y < 560.0 or p2d.y > 680.0):
		return WATER_Y + 0.10
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.24, 0.42, 0.72),
		Color(0.64, 0.74, 0.88),
		Color(0.56, 0.64, 0.76),
		1.18,
		Color(1.0, 0.94, 0.82),
		0.0022
	)
	_build_ground_and_canal(root)
	_build_bridge_and_buildings(root, handles)
	_build_props_and_lanterns(root, region_ref, assets_ref, handles)
	return handles


static func _add_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var m := HD2DLib.make_textured_box(Vector3(rect.size.x / PX_PER_M, thickness, rect.size.y / PX_PER_M), tex_path, uv_dens, 0.88, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_ground_and_canal(root: Node3D) -> void:
	# Canal peat floor + water plane
	_add_slab(root, Rect2(870, -600, 180, 2400), -1.55, 0.40, TEX_PEAT, 0.50, Color(0.38, 0.42, 0.44))
	var water := HD2DLib.make_water_plane(
		Vector2(164.0 / PX_PER_M, 2400.0 / PX_PER_M),
		Color(0.05, 0.16, 0.25),
		Color(0.14, 0.34, 0.46),
		Color(0.46, 0.70, 0.80)
	)
	water.position = to_3d(Vector2(960.0, 640.0), WATER_Y)
	root.add_child(water)

	# Splat terrain material for West Drift Circuit & East Demolition Plaza
	var splat_rect := Rect2(-200, -200, 2320, 1680)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 256, 160)
	sc.paint_mottle(1, 0.55, 0.006, 0.42, 701)
	sc.paint_rect(Rect2(140, 340, 740, 620), 0, 0.95, 52.0, 32.0)
	sc.paint_rect(Rect2(1040, 340, 880, 620), 0, 0.95, 52.0, 32.0)
	sc.paint_rect(Rect2(200, 420, 620, 460), 2, 0.92, 46.0, 26.0)
	sc.paint_rect(Rect2(1100, 420, 720, 460), 2, 0.92, 46.0, 26.0)
	var splat_mat := TerrainSplat.create_material(sc.build_texture(true), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_DIRT,
		"tex_g": TEX_STONE,
		"tex_b": TEX_FLEMISH_COBBLE,
		"tex_a": TEX_HARBOR_COBBLE,
		"tint_base": Color(0.86, 0.94, 0.82),
		"tint_r": Color(0.92, 0.88, 0.80),
		"tint_g": Color(0.84, 0.86, 0.88),
		"tint_b": Color(0.96, 0.95, 0.92),
		"tint_a": Color(0.94, 0.94, 0.96),
		"uv_base": 0.50,
		"uv_r": 0.56,
		"uv_g": 0.62,
		"uv_b": 0.64,
		"uv_a": 0.68,
		"side_layer": 4,
		"wet_layer": 0,
		"wobble_world_m": 1.2,
		"edge_noise_amp": 0.34,
		"blend_sharpness": 0.56,
		"fusion_softness": 0.62,
		"seam_tint_amp": 0.14,
		"dist_anti_moire": 0.74,
		"macro_var_amp": 0.14,
	})
	_add_slab(root, Rect2(-600, -600, 1480, 2400), 0.0, 1.85, TEX_FLEMISH_COBBLE, 0.55).material_override = splat_mat
	_add_slab(root, Rect2(1040, -600, 1480, 2400), 0.0, 1.85, TEX_FLEMISH_COBBLE, 0.55).material_override = splat_mat

	# Stone canal quay walls
	for qx: float in [873.0, 1047.0]:
		_add_slab(root, Rect2(qx - 7.0, -600, 14, 1160), 0.02, 1.75, TEX_STONE, 0.72, Color(0.86, 0.88, 0.90))
		_add_slab(root, Rect2(qx - 7.0, 680, 14, 1120), 0.02, 1.75, TEX_STONE, 0.72, Color(0.86, 0.88, 0.90))

	HD2DLib.build_horizon_treeline_3d(root, 36.0, 32.0, Color(0.14, 0.22, 0.20))


static func _build_bridge_and_buildings(root: Node3D, handles: Dictionary) -> void:
	# Wide Stone Arch Bridge (open low-curb N/S edges so Euphoria ragdolls can grab ledges!)
	var b_rect := Rect2(860, 560, 200, 120)
	_add_slab(root, b_rect, 0.12, 0.26, TEX_HARBOR_COBBLE, 0.68, Color(0.96, 0.95, 0.94))
	for px: float in [876.0, 1044.0]:
		var pier := HD2DLib.make_textured_box(Vector3(0.45, 1.65, b_rect.size.y / PX_PER_M + 0.16), TEX_STONE, 0.72, 0.90)
		pier.position = to_3d(Vector2(px, 620.0), -0.72)
		root.add_child(pier)
	for py: float in [563.0, 677.0]:
		var curb := HD2DLib.make_textured_box(Vector3(b_rect.size.x / PX_PER_M, 0.16, 0.14), TEX_STONE, 0.80, 0.90)
		curb.position = to_3d(Vector2(960.0, py), 0.20)
		root.add_child(curb)

	# 4 Flemish Guildhall Facades framing North side of Arena
	var bspecs := [
		{"rect": Rect2(140, 110, 250, 130), "tex": "city_guildhall_6b.png", "wall": TEX_BRICK, "roof": TEX_SLATE_ROOF, "h": 2.9},
		{"rect": Rect2(480, 110, 230, 130), "tex": "city_bakery_4b.png", "wall": TEX_PLASTER, "roof": TEX_CLAY_ROOF, "h": 2.5},
		{"rect": Rect2(1170, 110, 250, 130), "tex": "city_weavers_6b.png", "wall": TEX_BRICK, "roof": TEX_SLATE_ROOF, "h": 2.8},
		{"rect": Rect2(1500, 110, 230, 130), "tex": "city_tavern_5b.png", "wall": TEX_PLASTER, "roof": TEX_CLAY_ROOF, "h": 2.5},
	]
	for bs in bspecs:
		var r: Rect2 = bs["rect"]
		BuildingComposer.build(root, to_3d(r.get_center(), 0.0), r.size.x / PX_PER_M, float(bs["h"]), 1.4, r.size.y / PX_PER_M, str(bs["tex"]), str(bs["wall"]), str(bs["roof"]), true, Color(1.0, 0.78, 0.36))

	# East Gate Archway to Bruges City
	for gy: float in [536.0, 704.0]:
		var g_pier := HD2DLib.make_textured_box(Vector3(0.75, 2.5, 0.75), TEX_STONE, 0.75, 0.90)
		g_pier.position = to_3d(Vector2(1870.0, gy), 1.25)
		root.add_child(g_pier)
	var arch := HD2DLib.make_textured_box(Vector3(0.70, 0.55, 4.1), TEX_STONE, 0.75, 0.90)
	arch.position = to_3d(Vector2(1870.0, 620.0), 2.55)
	root.add_child(arch)
	handles["east_gate_pos"] = to_3d(Vector2(1870.0, 620.0), 1.6)

	# 4 Stone Wheel-Breaker Bollards with iron caps
	for bp: Vector2 in [Vector2(625, 525), Vector2(625, 719), Vector2(265, 749), Vector2(1119, 499)]:
		var bol := HD2DLib.make_textured_cylinder(0.18, 0.24, 0.68, TEX_STONE, 0.85, 0.88)
		bol.position = to_3d(bp, 0.34)
		root.add_child(bol)
		var ring := HD2DLib.make_color_box(Vector3(0.40, 0.08, 0.40), Color(0.18, 0.18, 0.20), 0.45, Color.BLACK, 0.0, 0.6)
		ring.position = to_3d(bp, 0.56)
		root.add_child(ring)


static func _build_props_and_lanterns(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	# Weather Bell-Post (3D oak post + golden bronze bell)
	var bell_p := Vector2(736, 492)
	var post := HD2DLib.make_color_box(Vector3(0.16, 1.55, 0.16), Color(0.36, 0.23, 0.12), 0.86)
	post.position = to_3d(bell_p, 0.775)
	root.add_child(post)
	var arm := HD2DLib.make_color_box(Vector3(0.55, 0.12, 0.12), Color(0.36, 0.23, 0.12), 0.86)
	arm.position = to_3d(bell_p + Vector2(12, 0), 1.48)
	root.add_child(arm)
	var bell := HD2DLib.make_textured_cylinder(0.14, 0.22, 0.30, TEX_STONE, 1.0, 0.35, Color(0.96, 0.78, 0.30))
	bell.position = to_3d(bell_p + Vector2(20, 0), 1.24)
	root.add_child(bell)

	# Arena Reset Lever
	var lev_p := Vector2(736, 748)
	var lev_base := HD2DLib.make_textured_box(Vector3(0.42, 0.22, 0.42), TEX_STONE, 0.9, 0.88)
	lev_base.position = to_3d(lev_p, 0.11)
	root.add_child(lev_base)
	var lev_bar := HD2DLib.make_color_box(Vector3(0.08, 0.65, 0.08), Color(0.24, 0.26, 0.30), 0.42, Color.BLACK, 0.0, 0.7)
	lev_bar.position = to_3d(lev_p, 0.45)
	lev_bar.rotation_degrees = Vector3(0.0, 0.0, 26.0)
	root.add_child(lev_bar)
	handles["reset_lever_bar"] = lev_bar

	# Wooden Horse Hitching Post beside Saddle Horse 1
	var hp := Vector2(455, 586)
	for hx_off: float in [-18.0, 18.0]:
		var hpost := HD2DLib.make_color_box(Vector3(0.11, 0.92, 0.11), Color(0.36, 0.23, 0.12), 0.86)
		hpost.position = to_3d(hp + Vector2(hx_off, 0.0), 0.46)
		root.add_child(hpost)
	var hrail := HD2DLib.make_color_box(Vector3(0.95, 0.09, 0.09), Color(0.46, 0.30, 0.15), 0.86)
	hrail.position = to_3d(hp, 0.80)
	root.add_child(hrail)

	# Lanterns
	var lpts: Array = region_ref.lanterns if region_ref != null else []
	var lspecs: Array = []
	for i in range(lpts.size()):
		var lp := Vector2(lpts[i])
		if assets_ref != null:
			var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_lantern.png"), "prop_lantern.png", 0.048, true, 0.24)
			lspr.position = to_3d(lp, 0.0)
			root.add_child(lspr)
		var fy := 0.82
		var bulb := HD2DLib.make_soft_glow_halo(to_3d(lp, fy), 0.46, Color(1.0, 0.78, 0.36), 0.30)
		root.add_child(bulb)
		lspecs.append({
			"pos": to_3d(lp, fy + 0.08),
			"bulb": bulb,
			"color": Color(1.0, 0.78, 0.38),
			"energy": 2.4,
			"range": 9.5,
			"attenuation": 1.5,
			"flicker_phase": float(i) * 1.1,
			"flicker_amp": 0.07,
		})
	handles["lantern_specs"] = lspecs
