extends RefCounted

## Procedural 3D diorama builder for First Golden Dragon Shrine (`old_heverlee_shrine`).
## Converts the 1600x960 3-chamber subterranean basalt shrine into an Octopath-style
## HD-2D cutaway dungeon with Devildragon Bas-Relief, Keystone Boulder & Weight Plate,
## Serpent Vent, lifting Iron Gates, sunken Water Chasm, Twin Braziers, and Sanctum Key.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MapData := preload("res://scripts/regions/OldHeverleeShrineMapData.gd")

const PX_PER_M := 40.0
const ORIGIN_2D := Vector2(800.0, 480.0)
const WATER_Y := -0.82

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"


static func ground_y_at(_p2d: Vector2) -> float:
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.03, 0.03, 0.05),
		Color(0.06, 0.06, 0.09),
		Color(0.04, 0.04, 0.07),
		0.45,
		Color(0.84, 0.86, 0.98),
		0.0065
	)

	_build_plinth_and_floors(root)
	_build_cutaway_walls(root)
	_build_shrine_props(root, region_ref, assets_ref, handles)
	return handles


static func _add_box_at_rect(parent: Node3D, rect: Rect2, y_bot: float, height: float, tex_path: String, uv_dens: float = 0.65, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, height, d), tex_path, uv_dens, 0.90)
	if tint != Color.WHITE and m.material_override is StandardMaterial3D:
		var mat := (m.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = tint
		m.material_override = mat
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _add_color_rect(parent: Node3D, rect: Rect2, y_bot: float, height: float, col: Color, rough: float = 0.86, emit_col: Color = Color.BLACK, emit_energy: float = 0.0) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_color_box(Vector3(w, height, d), col, rough, emit_col, emit_energy, 0.10)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_plinth_and_floors(root: Node3D) -> void:
	# Dark obsidian diorama plinth under entire shrine footprint
	_add_color_rect(root, Rect2(56, 96, 1492, 768), -1.55, 0.55, Color(0.05, 0.05, 0.08), 0.95)
	_add_ground_slab_chasm(root)

	# 3 chambers + 2 threshold floors (splitting Room 2 around CHASM_RECT)
	for fl: Rect2 in MapData.get_room_floors():
		if fl.intersects(MapData.CHASM_RECT):
			var r_l := Rect2(fl.position.x, fl.position.y, MapData.CHASM_RECT.position.x - fl.position.x, fl.size.y)
			var r_r := Rect2(MapData.CHASM_RECT.end.x, fl.position.y, fl.end.x - MapData.CHASM_RECT.end.x, fl.size.y)
			_add_box_at_rect(root, r_l, -1.05, 1.05, TEX_STONE, 0.62, Color(0.46, 0.46, 0.52))
			_add_box_at_rect(root, r_r, -1.05, 1.05, TEX_STONE, 0.62, Color(0.46, 0.46, 0.52))
		else:
			_add_box_at_rect(root, fl, -1.05, 1.05, TEX_STONE, 0.62, Color(0.46, 0.46, 0.52))

	# Golden chasm bank rims
	_add_color_rect(root, Rect2(MapData.CHASM_RECT.position.x - 4, MapData.CHASM_RECT.position.y, 6, MapData.CHASM_RECT.size.y), 0.0, 0.03, Color(0.84, 0.68, 0.30), 0.55)
	_add_color_rect(root, Rect2(MapData.CHASM_RECT.end.x - 2, MapData.CHASM_RECT.position.y, 6, MapData.CHASM_RECT.size.y), 0.0, 0.03, Color(0.84, 0.68, 0.30), 0.55)

	# Sun-serpent golden floor inlay in Sanctum Room 3
	var inlay := HD2DLib.make_color_box(Vector3(3.2, 0.012, 3.2), Color(0.76, 0.60, 0.24), 0.55, Color(0.84, 0.68, 0.26), 0.18, 0.35)
	inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inlay.position = to_3d(MapData.PEDESTAL_POS, 0.008)
	root.add_child(inlay)


static func _add_ground_slab_chasm(root: Node3D) -> void:
	_add_box_at_rect(root, MapData.CHASM_RECT, -1.55, 0.35, TEX_PEAT, 0.55, Color(0.28, 0.30, 0.34))
	var water := HD2DLib.make_water_plane(
		Vector2(MapData.CHASM_RECT.size.x / PX_PER_M, MapData.CHASM_RECT.size.y / PX_PER_M),
		Color(0.03, 0.10, 0.18),
		Color(0.10, 0.22, 0.34),
		Color(0.32, 0.50, 0.62)
	)
	water.position = to_3d(MapData.CHASM_RECT.get_center(), WATER_Y)
	root.add_child(water)


static func _build_cutaway_wall(parent: Node3D, rect: Rect2, height: float, cutaway_dir: Vector2 = Vector2.ZERO) -> void:
	var wm := _add_box_at_rect(parent, rect, 0.0, height, TEX_BASALT, 0.65, Color(0.76, 0.76, 0.84))
	var cap := Rect2(rect.position - Vector2(2, 2), rect.size + Vector2(4, 4))
	var cm := _add_box_at_rect(parent, cap, height, 0.10, TEX_BASALT, 0.72, Color(0.88, 0.86, 0.92))
	if cutaway_dir.length_squared() > 0.01:
		HD2DLib.tag_cutaway_wall(wm, cutaway_dir)
		HD2DLib.tag_cutaway_wall(cm, cutaway_dir)


static func _build_cutaway_walls(root: Node3D) -> void:
	# 2.4m North, West, East outer basalt walls (tagged for 360 orbit lowering)
	_build_cutaway_wall(root, Rect2(60, 100, 1484, 52), 2.4, Vector2(0, -1))
	_build_cutaway_wall(root, Rect2(60, 152, 52, 656), 2.4, Vector2(-1, 0))
	_build_cutaway_wall(root, Rect2(1492, 152, 52, 656), 2.4, Vector2(1, 0))
	var motes := HD2DLib.make_ember_particles(Vector3(14.0, 1.2, 6.0), 28)
	motes.position = to_3d(Vector2(800.0, 480.0), 0.7)
	root.add_child(motes)

	# 0.38m low cutaway South lip
	_build_cutaway_wall(root, Rect2(60, 808, 1484, 52), 0.38)

	# 2.4m interior dividing walls around Thresholds 1 & 2
	_build_cutaway_wall(root, Rect2(534, 152, 38, 282), 2.4)
	_build_cutaway_wall(root, Rect2(534, 526, 38, 282), 2.4)
	_build_cutaway_wall(root, Rect2(1068, 152, 38, 282), 2.4)
	_build_cutaway_wall(root, Rect2(1068, 526, 38, 282), 2.4)


static func _build_shrine_props(root: Node3D, region_ref, assets_ref, handles: Dictionary) -> void:
	if assets_ref == null:
		return

	# South Exit Stairs & East Secret Escape Stairs
	var south_stairs := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crypt_stairs.png"), "prop_crypt_stairs.png", 0.052)
	south_stairs.position = to_3d(MapData.EXIT_SOUTH_RECT.get_center(), 0.02)
	root.add_child(south_stairs)

	var east_stairs := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_crypt_stairs.png"), "prop_crypt_stairs.png", 0.052)
	east_stairs.position = to_3d(MapData.BACK_STAIRS_RECT.get_center(), 0.02)
	east_stairs.visible = GameState.boy_heverlee_relic_found
	root.add_child(east_stairs)
	handles["east_stairs_spr"] = east_stairs

	# Devildragon Bas-Relief on Room 1 North wall
	var relief_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_devildragon_relief.png"), "prop_devildragon_relief.png", 0.058, true, 0.14)
	relief_spr.position = to_3d(MapData.RELIEF_POS, 0.45)
	root.add_child(relief_spr)

	# Bronze Weight Plate (3D floor mechanism)
	var plate_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_weight_plate_up.png"), "prop_weight_plate_up.png", 0.048, false, 0.0, false)
	plate_spr.offset = Vector2.ZERO
	plate_spr.position = to_3d(MapData.PLATE_POS, 0.012)
	root.add_child(plate_spr)
	handles["plate_spr"] = plate_spr

	# Serpent Vent
	var vent_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_serpent_vent.png"), "prop_shrine_serpent_vent.png", 0.050, false)
	vent_spr.position = to_3d(MapData.SERPENT_VENT_POS, 0.02)
	root.add_child(vent_spr)
	handles["vent_spr"] = vent_spr

	# Dynamic Keystone Boulder
	var bpos: Vector2 = region_ref.boulder_pos if region_ref != null else MapData.BOULDER_START_POS
	var boulder_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_boulder.png"), "prop_shrine_boulder.png", 0.054, true, 0.0, true, true, 0.42, 0.28)
	boulder_spr.position = to_3d(bpos, 0.0)
	root.add_child(boulder_spr)
	handles["boulder_spr"] = boulder_spr

	# Iron Gate 1 & Gate 2 (3D iron portcullis slabs that lift smoothly)
	var g1 := _add_color_rect(root, MapData.GATE1_RECT, 0.0, 2.25, Color(0.24, 0.24, 0.28), 0.48)
	handles["gate1_mesh"] = g1
	handles["gate1_closed_y"] = 1.125
	var g2 := _add_color_rect(root, MapData.GATE2_RECT, 0.0, 2.25, Color(0.24, 0.24, 0.28), 0.48)
	handles["gate2_mesh"] = g2
	handles["gate2_closed_y"] = 1.125

	# Chasm Grapple Posts
	for cp: Vector2 in [MapData.CHASM_POST_W, MapData.CHASM_POST_E]:
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_winch_post.png", "prop_rigging_post.png"), "prop_winch_post.png", 0.050, true, 0.18, true, true, 0.30, 0.20)
		pspr.position = to_3d(cp, 0.0)
		root.add_child(pspr)

	# Twin Braziers (Sconce W & Sconce E) + soft flame halos
	var sw_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_sconce_off.png"), "prop_shrine_sconce_off.png", 0.052, true, 0.0, true, true, 0.34, 0.22)
	sw_spr.position = to_3d(MapData.SCONCE_W_POS, 0.0)
	root.add_child(sw_spr)
	var sw_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.SCONCE_W_POS, 0.92), 0.62, Color(1.0, 0.78, 0.30), 0.34)
	sw_halo.visible = false
	root.add_child(sw_halo)
	handles["sconce_w_spr"] = sw_spr
	handles["sconce_w_halo"] = sw_halo

	var se_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_sconce_off.png"), "prop_shrine_sconce_off.png", 0.052, true, 0.0, true, true, 0.34, 0.22)
	se_spr.position = to_3d(MapData.SCONCE_E_POS, 0.0)
	root.add_child(se_spr)
	var se_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.SCONCE_E_POS, 0.92), 0.62, Color(1.0, 0.78, 0.30), 0.34)
	se_halo.visible = false
	root.add_child(se_halo)
	handles["sconce_e_spr"] = se_spr
	handles["sconce_e_halo"] = se_halo

	# Golden Sanctum Pedestal + Shrine Key sprite + soft halo
	var ped_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_pedestal.png"), "prop_shrine_pedestal.png", 0.056, true, 0.15, true, true, 0.42, 0.28)
	ped_spr.position = to_3d(MapData.PEDESTAL_POS, 0.0)
	root.add_child(ped_spr)

	var key_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_key_relic.png", "icon_shrine_key.png"), "prop_shrine_key_relic.png", 0.044, false, 0.55)
	key_spr.position = to_3d(MapData.PEDESTAL_POS, 1.15)
	key_spr.visible = not GameState.boy_heverlee_relic_found
	root.add_child(key_spr)
	var key_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.PEDESTAL_POS, 1.25), 0.56, Color(1.0, 0.86, 0.34), 0.32)
	key_halo.visible = not GameState.boy_heverlee_relic_found
	root.add_child(key_halo)
	handles["key_spr"] = key_spr
	handles["key_halo"] = key_halo
